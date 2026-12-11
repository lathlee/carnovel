//
//  main.m
//  CacheClean — iPhone 缓存清理（扫描 → 勾选 → 清理）
//
//  沙盒访问引擎来自 WQ Files (GPL-3.0-or-later)，基于 worse_query
//  https://github.com/forcequitOS/worse_query by Taj C (forcequit)
//  https://github.com/kolbicz/WQFiles
//
//  本文件是为此需求重写的极简 UI：只做缓存扫描和批量清理。
//

#import <UIKit/UIKit.h>
#import "WQAccess.h"
#import "WQLaunchServices.h"

static NSString *const kCCCellID = @"CCAppCell";

// 首次扫描可能需要按 inode 找 LaunchServices 数据库；允许它继续。
static BOOL CCConfirmFullScan(NSString *what, int64_t ids, double seconds)
{
    (void)what; (void)ids; (void)seconds;
    return YES;
}
static void CCFullScanProgress(int64_t done, int64_t total, BOOL finished)
{
    (void)done; (void)total; (void)finished;
}

static NSString *CCBytes(unsigned long long bytes)
{
    if (bytes < 1024) return [NSString stringWithFormat:@"%llu B", bytes];
    if (bytes < 1024 * 1024) return [NSString stringWithFormat:@"%.1f KB", bytes / 1024.0];
    if (bytes < 1024ULL * 1024 * 1024) return [NSString stringWithFormat:@"%.1f MB", bytes / (1024.0 * 1024.0)];
    return [NSString stringWithFormat:@"%.2f GB", bytes / (1024.0 * 1024.0 * 1024.0)];
}

#pragma mark - Model

@interface CCAppItem : NSObject
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *container;
@property (nonatomic, assign) unsigned long long caches;
@property (nonatomic, assign) unsigned long long temp;
@property (nonatomic, assign) BOOL selected;
- (unsigned long long)total;
@end

@implementation CCAppItem
- (unsigned long long)total { return self.caches + self.temp; }
@end

#pragma mark - Log screen

@interface CCLogViewController : UIViewController
@end

@implementation CCLogViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"日志";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UITextView *tv = [[UITextView alloc] initWithFrame:CGRectZero];
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    tv.font = [UIFont fontWithName:@"Menlo" size:12];
    tv.editable = NO;
    NSString *log = wq_log_text();
    tv.text = log.length ? log : @"(暂无日志)";
    [self.view addSubview:tv];
    [NSLayoutConstraint activateConstraints:@[
        [tv.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [tv.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [tv.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [tv.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
    ]];

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                                      target:self
                                                      action:@selector(shareLog)];
}

- (void)shareLog
{
    NSArray *items = @[wq_log_text() ?: @""];
    UIActivityViewController *ac = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    ac.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - Main screen

@interface CCRootViewController : UITableViewController <UISearchBarDelegate>
@property (nonatomic, strong) NSArray<CCAppItem *> *allItems;
@property (nonatomic, strong) NSArray<CCAppItem *> *shownItems;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) WQScanCancellation *scanCancel;
@property (nonatomic, assign) BOOL busy;
@end

@implementation CCRootViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"缓存清理";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:kCCCellID];
    self.tableView.rowHeight = 62;
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventValueChanged];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 96)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UISearchBar *sb = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 50)];
    sb.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sb.placeholder = @"搜索 App 名称或 Bundle ID";
    sb.delegate = self;
    [header addSubview:sb];
    self.searchBar = sb;

    UILabel *status = [[UILabel alloc] initWithFrame:CGRectMake(12, 52, 296, 40)];
    status.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    status.font = [UIFont systemFontOfSize:13];
    status.textColor = [UIColor secondaryLabelColor];
    status.numberOfLines = 2;
    status.text = @"点「扫描」开始。清理前请先关闭目标 App。";
    [header addSubview:status];
    self.statusLabel = status;
    self.tableView.tableHeaderView = header;

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"日志" style:UIBarButtonItemStylePlain target:self action:@selector(logTapped)];
    [self buildToolbar];

    NSString *group = wq_app_group();
    if (!group.length) {
        [self alert:@"缺少 App Group"
            message:@"签名工具没有带上 App Group，清理功能无法工作。\n请用 AltStore / SideStore 自签（它们会自动添加 App Group），不要用 Sideloadly 免费账号签名。"];
    }
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    self.navigationController.toolbarHidden = NO;
}

- (void)buildToolbar
{
    UIBarButtonItem *scan = [[UIBarButtonItem alloc] initWithTitle:@"扫描" style:UIBarButtonItemStyleDone target:self action:@selector(scanTapped)];
    UIBarButtonItem *all = [[UIBarButtonItem alloc] initWithTitle:@"全选" style:UIBarButtonItemStylePlain target:self action:@selector(selectAll)];
    UIBarButtonItem *none = [[UIBarButtonItem alloc] initWithTitle:@"全不选" style:UIBarButtonItemStylePlain target:self action:@selector(selectNone)];
    UIBarButtonItem *clean = [[UIBarButtonItem alloc] initWithTitle:@"清理所选" style:UIBarButtonItemStyleDone target:self action:@selector(cleanTapped)];
    self.toolbarItems = @[scan,
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
        all, none,
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
        clean];
}

- (void)setBusy:(BOOL)busy
{
    _busy = busy;
    for (UIBarButtonItem *item in self.toolbarItems) item.enabled = !busy || item.title.length == 0;
    if (!busy) [self.refreshControl endRefreshing];
}

- (void)alert:(NSString *)title message:(NSString *)message
{
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)logTapped
{
    [self.navigationController pushViewController:[CCLogViewController new] animated:YES];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText
{
    [self applyFilter];
}

- (void)applyFilter
{
    NSString *q = self.searchBar.text ?: @"";
    if (!q.length) {
        self.shownItems = self.allItems;
    } else {
        NSMutableArray *result = [NSMutableArray array];
        for (CCAppItem *item in self.allItems) {
            if ([item.name localizedCaseInsensitiveContainsString:q] || [item.bundleID localizedCaseInsensitiveContainsString:q]) {
                [result addObject:item];
            }
        }
        self.shownItems = result;
    }
    [self.tableView reloadData];
}

#pragma mark Scan

- (void)scanTapped
{
    if (self.busy) return;
    if (!wq_app_group().length) {
        [self alert:@"缺少 App Group" message:@"请用 AltStore / SideStore 重新签名安装。"];
        return;
    }

    self.busy = YES;
    self.scanCancel = [WQScanCancellation new];
    self.statusLabel.text = @"扫描中… 正在查找 App 容器";
    WQScanCancellation *cancel = self.scanCancel;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        wq_set_container_list_provider(&wq_ls_container_paths);
        wq_set_container_label_resolver(&wq_container_label);
        wq_set_full_scan_ui(CCConfirmFullScan, CCFullScanProgress);
        wq_display_names_reset_miss();
        wq_load_display_names();

        NSArray<NSString *> *paths = wq_enumerate(@"/var/mobile/Containers/Data/Application", 0, cancel,
            ^(int64_t done, int64_t total, NSUInteger found) {
                (void)done; (void)total;
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.statusLabel.text = [NSString stringWithFormat:@"扫描中… 已找到 %lu 个容器", (unsigned long)found];
                });
            });
        if (!paths) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.busy = NO;
                self.statusLabel.text = @"扫描失败，请打开「日志」查看原因。";
                [self alert:@"扫描失败" message:@"无法列出 App 容器。可能是签名丢掉了 App Group，或 iOS 版本不受支持。详情见「日志」。"];
            });
            return;
        }

        NSMutableArray<CCAppItem *> *items = [NSMutableArray array];
        NSUInteger step = 0;
        for (NSString *container in paths) {
            if (cancel.isCancelled) break;
            NSString *bid = wq_container_label(container) ?: wq_bundle_id_for_container(container);
            if (!bid.length) continue;
            NSString *name = wq_display_name(bid) ?: bid;

            unsigned long long cb = 0, tb = 0;
            wq_measure_tree([container stringByAppendingPathComponent:@"Library/Caches"], cancel, &cb);
            if (cancel.isCancelled) break;
            wq_measure_tree([container stringByAppendingPathComponent:@"tmp"], cancel, &tb);
            if (cb + tb == 0) continue;

            CCAppItem *item = [CCAppItem new];
            item.bundleID = bid;
            item.name = name;
            item.container = container;
            item.caches = cb;
            item.temp = tb;
            item.selected = (cb + tb) >= 50ULL * 1024 * 1024;   // 默认勾选 50MB 以上
            [items addObject:item];

            step++;
            if (step % 5 == 0) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.statusLabel.text = [NSString stringWithFormat:@"测量缓存… %lu / %lu", (unsigned long)step, (unsigned long)paths.count];
                });
            }
        }

        [items sortUsingComparator:^NSComparisonResult(CCAppItem *a, CCAppItem *b) { return [@(b.total) compare:@(a.total)]; }];
        NSArray *finalItems = [items copy];

        dispatch_async(dispatch_get_main_queue(), ^{
            self.allItems = finalItems;
            [self applyFilter];
            self.busy = NO;
            unsigned long long sum = 0;
            for (CCAppItem *i in finalItems) sum += i.total;
            self.statusLabel.text = [NSString stringWithFormat:@"扫描完成：%lu 个 App，缓存共 %@（已默认勾选 ≥50MB）",
                                     (unsigned long)finalItems.count, CCBytes(sum)];
        });
    });
}

#pragma mark Selection / Clean

- (NSArray<CCAppItem *> *)selectedItems
{
    NSMutableArray *result = [NSMutableArray array];
    for (CCAppItem *item in self.allItems) if (item.selected) [result addObject:item];
    return result;
}

- (void)selectAll
{
    for (CCAppItem *item in self.shownItems) item.selected = YES;
    [self.tableView reloadData];
}

- (void)selectNone
{
    for (CCAppItem *item in self.allItems) item.selected = NO;
    [self.tableView reloadData];
}

- (void)cleanTapped
{
    NSArray<CCAppItem *> *selected = [self selectedItems];
    if (!selected.count) {
        [self alert:@"没有选择" message:@"请先勾选要清理的 App。"];
        return;
    }
    unsigned long long sum = 0;
    for (CCAppItem *item in selected) sum += item.total;

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"确认清理"
        message:[NSString stringWithFormat:@"将删除 %lu 个 App 的 Library/Caches 与 tmp，约 %@。\n\n请先关闭这些 App。清理不可撤销。",
                 (unsigned long)selected.count, CCBytes(sum)]
        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"清理" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        (void)a;
        [self cleanItems:selected];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)cleanItems:(NSArray<CCAppItem *> *)items
{
    self.busy = YES;
    NSUInteger total = items.count;
    __block NSUInteger done = 0;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        unsigned long long freed = 0;
        NSUInteger failed = 0;
        for (CCAppItem *item in items) {
            unsigned long long f1 = 0, f2 = 0;
            BOOL ok1 = wq_purge_contents([item.container stringByAppendingPathComponent:@"Library/Caches"], &f1);
            BOOL ok2 = wq_purge_contents([item.container stringByAppendingPathComponent:@"tmp"], &f2);
            freed += f1 + f2;
            if (!ok1 || !ok2) failed++;
            done++;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.statusLabel.text = [NSString stringWithFormat:@"清理中… %lu / %lu", (unsigned long)done, (unsigned long)total];
            });
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO;
            NSString *msg = [NSString stringWithFormat:@"已释放 %@%@", CCBytes(freed), failed ? [NSString stringWithFormat:@"\n%lu 个 App 部分清理失败，详见日志。", (unsigned long)failed] : @""];
            UIAlertController *doneAc = [UIAlertController alertControllerWithTitle:@"清理完成" message:msg preferredStyle:UIAlertControllerStyleAlert];
            [doneAc addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                (void)a;
                [self scanTapped];
            }]];
            [self presentViewController:doneAc animated:YES completion:nil];
        });
    });
}

#pragma mark Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    (void)tableView; (void)section;
    return self.shownItems.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kCCCellID forIndexPath:indexPath];
    CCAppItem *item = self.shownItems[indexPath.row];
    cell.textLabel.text = item.name;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  ·  缓存 %@  ·  临时 %@", item.bundleID, CCBytes(item.caches), CCBytes(item.temp)];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:11];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = item.selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    CCAppItem *item = self.shownItems[indexPath.row];
    item.selected = !item.selected;
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end

#pragma mark - App delegate

@interface CCAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation CCAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
    (void)application; (void)launchOptions;
    CCRootViewController *root = [CCRootViewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    nav.toolbarHidden = NO;
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    return YES;
}

@end

int main(int argc, char *argv[])
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(CCAppDelegate.class));
    }
}
