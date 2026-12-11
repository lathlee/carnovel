//
//  main.m
//  CacheClean — iPhone 缓存清理（扫描 → 勾选 → 清理）
//
//  沙盒访问引擎来自 WQ Files (GPL-3.0-or-later)，基于 worse_query
//  https://github.com/forcequitOS/worse_query by Taj C (forcequit)
//  https://github.com/kolbicz/WQFiles
//

#import <UIKit/UIKit.h>
#import "WQAccess.h"
#import "WQLaunchServices.h"

static NSString *const kCCCellID = @"CCAppCell";
static NSString *const kCCRescanNotification = @"CCRescanNotification";

// 强制 Value1 样式：左侧名称、右侧数字
@interface CCValue1Cell : UITableViewCell
@end
@implementation CCValue1Cell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    (void)style;
    return [super initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:reuseIdentifier];
}
@end

@interface CCInfoButton : UIButton
@property (nonatomic, assign) NSInteger section;
@property (nonatomic, assign) NSInteger row;
@end
@implementation CCInfoButton
@end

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
                                                      target:self action:@selector(shareLog)];
}

- (void)shareLog
{
    UIActivityViewController *ac = [[UIActivityViewController alloc]
        initWithActivityItems:@[wq_log_text() ?: @""] applicationActivities:nil];
    ac.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - Per-app detail screen

@interface CCAppDetailViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) CCAppItem *item;
@end

@implementation CCAppDetailViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = self.item.name;
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UITableView *tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    tv.dataSource = self;
    tv.delegate = self;
    [tv registerClass:CCValue1Cell.class forCellReuseIdentifier:@"detail"];
    [self.view addSubview:tv];
    [NSLayoutConstraint activateConstraints:@[
        [tv.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [tv.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [tv.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [tv.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
    ]];

    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 70)];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(20, 12, footer.bounds.size.width - 40, 44);
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [button setTitle:[NSString stringWithFormat:@"只清理这个 App（%@）", CCBytes(self.item.total)]
            forState:UIControlStateNormal];
    button.backgroundColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.38 alpha:1.0];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.layer.cornerRadius = 10;
    [button addTarget:self action:@selector(cleanOne) forControlEvents:UIControlEventTouchUpInside];
    [footer addSubview:button];
    tv.tableFooterView = footer;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    (void)tableView; (void)section;
    return 7;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"detail" forIndexPath:indexPath];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.textLabel.font = [UIFont systemFontOfSize:14];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:14];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 2;

    switch (indexPath.row) {
        case 0:
            cell.textLabel.text = @"App 名称"; cell.detailTextLabel.text = self.item.name; break;
        case 1:
            cell.textLabel.text = @"Bundle ID"; cell.detailTextLabel.text = self.item.bundleID; break;
        case 2:
            cell.textLabel.text = @"缓存 Library/Caches";
            cell.detailTextLabel.text = CCBytes(self.item.caches);
            cell.detailTextLabel.textColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.38 alpha:1.0];
            break;
        case 3:
            cell.textLabel.text = @"临时文件 tmp";
            cell.detailTextLabel.text = CCBytes(self.item.temp);
            cell.detailTextLabel.textColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.38 alpha:1.0];
            break;
        case 4:
            cell.textLabel.text = @"合计可清理";
            cell.detailTextLabel.text = CCBytes(self.item.total);
            cell.detailTextLabel.font = [UIFont boldSystemFontOfSize:17];
            cell.detailTextLabel.textColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.38 alpha:1.0];
            break;
        case 5:
            cell.textLabel.text = @"容器路径";
            cell.detailTextLabel.text = self.item.container;
            cell.detailTextLabel.font = [UIFont systemFontOfSize:10];
            break;
        case 6: {
            cell.textLabel.text = @"加入清理名单";
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = self.item.selected;
            [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            break;
        }
        default: break;
    }
    return cell;
}

- (void)switchChanged:(UISwitch *)sender
{
    self.item.selected = sender.on;
}

- (void)cleanOne
{
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"确认清理"
        message:[NSString stringWithFormat:@"删除「%@」的 Library/Caches 与 tmp，约 %@。\n请先关闭该 App，操作不可撤销。",
                 self.item.name, CCBytes(self.item.total)]
        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"清理" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        (void)a;
        [self performClean];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)performClean
{
    CCAppItem *item = self.item;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        unsigned long long f1 = 0, f2 = 0;
        BOOL ok1 = wq_purge_contents([item.container stringByAppendingPathComponent:@"Library/Caches"], &f1);
        BOOL ok2 = wq_purge_contents([item.container stringByAppendingPathComponent:@"tmp"], &f2);
        unsigned long long freed = f1 + f2;
        BOOL ok = ok1 && ok2;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIAlertController *done = [UIAlertController alertControllerWithTitle:@"清理完成"
                message:[NSString stringWithFormat:@"已释放 %@%@", CCBytes(freed),
                         ok ? @"" : @"\n部分目录清理失败，详见日志。"]
                preferredStyle:UIAlertControllerStyleAlert];
            [done addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                (void)a;
                [NSNotificationCenter.defaultCenter postNotificationName:kCCRescanNotification object:nil];
                [self.navigationController popViewControllerAnimated:YES];
            }]];
            [self presentViewController:done animated:YES completion:nil];
        });
    });
}

@end

#pragma mark - Main screen

@interface CCRootViewController : UITableViewController <UISearchBarDelegate>
@property (nonatomic, strong) NSArray<CCAppItem *> *allItems;
@property (nonatomic, strong) NSArray<CCAppItem *> *shownItems;
@property (nonatomic, strong) NSArray<NSArray<CCAppItem *> *> *sections;
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UILabel *summaryBig;
@property (nonatomic, strong) UILabel *summarySub;
@property (nonatomic, strong) UILabel *summaryDetail;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) WQScanCancellation *scanCancel;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) unsigned long long maxTotal;
@end

@implementation CCRootViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"缓存清理";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    [self.tableView registerClass:CCValue1Cell.class forCellReuseIdentifier:kCCCellID];
    self.tableView.rowHeight = 66;
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventValueChanged];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(scanTapped)
                                              name:kCCRescanNotification object:nil];

    [self buildHeader];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"日志" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(logTapped)];
    [self buildToolbar];

    if (!wq_app_group().length) {
        [self alert:@"缺少 App Group"
            message:@"签名工具没有带上 App Group，清理功能无法工作。\n请用 AltStore / SideStore 自签（它们会自动添加 App Group），不要用 Sideloadly 免费账号签名。"];
    }
}

- (void)dealloc
{
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)buildHeader
{
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 170)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    UISearchBar *sb = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 50)];
    sb.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sb.placeholder = @"搜索 App 名称或 Bundle ID";
    sb.delegate = self;
    [header addSubview:sb];
    self.searchBar = sb;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(10, 54, 300, 86)];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    card.backgroundColor = [UIColor colorWithRed:0.94 green:0.97 blue:0.95 alpha:1.0];
    card.layer.cornerRadius = 10;
    [header addSubview:card];

    UILabel *big = [[UILabel alloc] initWithFrame:CGRectMake(14, 8, 272, 32)];
    big.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    big.font = [UIFont boldSystemFontOfSize:21];
    big.textColor = [UIColor colorWithRed:0.08 green:0.45 blue:0.31 alpha:1.0];
    big.text = @"已选可清理 0 B";
    [card addSubview:big];
    self.summaryBig = big;

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(14, 40, 272, 20)];
    sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sub.font = [UIFont systemFontOfSize:12];
    sub.textColor = [UIColor darkGrayColor];
    sub.text = @"共扫出 0 B · 0 个 App · 已选 0 项";
    [card addSubview:sub];
    self.summarySub = sub;

    UILabel *detail = [[UILabel alloc] initWithFrame:CGRectMake(14, 62, 272, 18)];
    detail.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    detail.font = [UIFont systemFontOfSize:11];
    detail.textColor = [UIColor secondaryLabelColor];
    detail.text = @"点行切换选中 · 点 ⓘ 看明细 · 清理前先关闭 App";
    [card addSubview:detail];
    self.summaryDetail = detail;

    UILabel *status = [[UILabel alloc] initWithFrame:CGRectMake(12, 146, 296, 20)];
    status.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    status.font = [UIFont systemFontOfSize:11];
    status.textColor = [UIColor secondaryLabelColor];
    status.text = @"";
    [header addSubview:status];
    self.statusLabel = status;

    self.tableView.tableHeaderView = header;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    self.navigationController.toolbarHidden = NO;
    [self.tableView reloadData];
    [self updateSummary];
}

- (void)buildToolbar
{
    UIBarButtonItem *scan = [[UIBarButtonItem alloc] initWithTitle:@"扫描" style:UIBarButtonItemStyleDone
                                                            target:self action:@selector(scanTapped)];
    UIBarButtonItem *all = [[UIBarButtonItem alloc] initWithTitle:@"全选" style:UIBarButtonItemStylePlain
                                                           target:self action:@selector(selectAll)];
    UIBarButtonItem *none = [[UIBarButtonItem alloc] initWithTitle:@"全不选" style:UIBarButtonItemStylePlain
                                                            target:self action:@selector(selectNone)];
    UIBarButtonItem *clean = [[UIBarButtonItem alloc] initWithTitle:@"清理所选" style:UIBarButtonItemStyleDone
                                                             target:self action:@selector(cleanTapped)];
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
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)logTapped
{
    [self.navigationController pushViewController:[CCLogViewController new] animated:YES];
}

- (void)updateSummary
{
    unsigned long long cache = 0, temp = 0, selected = 0;
    NSUInteger selectedCount = 0;
    for (CCAppItem *item in self.allItems) {
        cache += item.caches;
        temp += item.temp;
        if (item.selected) { selected += item.total; selectedCount++; }
    }
    self.summaryBig.text = [NSString stringWithFormat:@"已选可清理 %@", CCBytes(selected)];
    self.summarySub.text = [NSString stringWithFormat:@"共扫出 %@ · %lu 个 App · 已选 %lu 项",
                            CCBytes(cache + temp), (unsigned long)self.allItems.count, (unsigned long)selectedCount];
    self.summaryDetail.text = [NSString stringWithFormat:@"缓存 %@ · 临时 %@ · 点行切换选中，点 ⓘ 看明细",
                               CCBytes(cache), CCBytes(temp)];
}

#pragma mark Filter + sections

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText
{
    (void)searchBar; (void)searchText;
    [self applyFilter];
}

- (void)applyFilter
{
    NSString *q = self.searchBar.text ?: @"";
    NSMutableArray *filtered = [NSMutableArray array];
    for (CCAppItem *item in self.allItems) {
        if (!q.length || [item.name localizedCaseInsensitiveContainsString:q] ||
            [item.bundleID localizedCaseInsensitiveContainsString:q]) [filtered addObject:item];
    }
    self.shownItems = filtered;

    NSMutableArray *big = [NSMutableArray array], *mid = [NSMutableArray array], *small = [NSMutableArray array];
    for (CCAppItem *item in filtered) {
        if (item.total >= 100ULL * 1024 * 1024) [big addObject:item];
        else if (item.total >= 10ULL * 1024 * 1024) [mid addObject:item];
        else [small addObject:item];
    }
    for (NSMutableArray *bucket in @[big, mid, small]) {
        [bucket sortUsingComparator:^NSComparisonResult(CCAppItem *a, CCAppItem *b) {
            return [@(b.total) compare:@(a.total)];
        }];
    }

    NSMutableArray *sections = [NSMutableArray array], *titles = [NSMutableArray array];
    if (big.count) {
        [sections addObject:[big copy]];
        [titles addObject:[NSString stringWithFormat:@"≥100 MB  ·  %lu 个 App", (unsigned long)big.count]];
    }
    if (mid.count) {
        [sections addObject:[mid copy]];
        [titles addObject:[NSString stringWithFormat:@"10–100 MB  ·  %lu 个 App", (unsigned long)mid.count]];
    }
    if (small.count) {
        [sections addObject:[small copy]];
        [titles addObject:[NSString stringWithFormat:@"<10 MB  ·  %lu 个 App", (unsigned long)small.count]];
    }
    self.sections = sections;
    self.sectionTitles = titles;
    unsigned long long largest = 1;
    for (CCAppItem *item in filtered) if (item.total > largest) largest = item.total;
    self.maxTotal = largest;

    [self.tableView reloadData];
    [self updateSummary];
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
    WQScanCancellation *cancel = self.scanCancel;
    self.summaryBig.text = @"扫描中…";
    self.summarySub.text = @"正在查找 App 容器";
    self.summaryDetail.text = @"首次扫描可能需要几分钟 · 点行切换选中，点 ⓘ 看明细";
    self.statusLabel.text = @"";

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
                    self.statusLabel.text = [NSString stringWithFormat:@"正在定位容器… 已找到 %lu 个", (unsigned long)found];
                });
            });
        if (!paths) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.busy = NO;
                self.summaryBig.text = @"扫描失败";
                self.statusLabel.text = @"请打开「日志」查看原因";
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
            item.selected = (cb + tb) >= 50ULL * 1024 * 1024;
            [items addObject:item];

            step++;
            if (step % 4 == 0) {
                unsigned long long running = 0;
                for (CCAppItem *i in items) running += i.total;
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.statusLabel.text = [NSString stringWithFormat:@"已测量 %lu / %lu 个容器 · 累计可清理 %@",
                                             (unsigned long)step, (unsigned long)paths.count, CCBytes(running)];
                });
            }
        }

        NSArray *finalItems = [items copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.allItems = finalItems;
            self.busy = NO;
            [self applyFilter];
            self.statusLabel.text = [NSString stringWithFormat:@"扫描完成 · 共检查 %lu 个容器", (unsigned long)paths.count];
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
    for (CCAppItem *item in self.allItems) item.selected = YES;
    [self.tableView reloadData];
    [self updateSummary];
}

- (void)selectNone
{
    for (CCAppItem *item in self.allItems) item.selected = NO;
    [self.tableView reloadData];
    [self updateSummary];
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
                self.statusLabel.text = [NSString stringWithFormat:@"清理中… %lu / %lu · 已释放 %@",
                                         (unsigned long)done, (unsigned long)total, CCBytes(freed)];
            });
        }
        unsigned long long totalFreed = freed;
        NSUInteger failedCount = failed;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO;
            NSString *msg = [NSString stringWithFormat:@"已释放 %@%@", CCBytes(totalFreed),
                failedCount ? [NSString stringWithFormat:@"\n%lu 个 App 部分清理失败，详见日志。", (unsigned long)failedCount] : @""];
            UIAlertController *doneAc = [UIAlertController alertControllerWithTitle:@"清理完成" message:msg
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [doneAc addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                (void)a;
                [self scanTapped];
            }]];
            [self presentViewController:doneAc animated:YES completion:nil];
        });
    });
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    (void)tableView;
    return self.sections.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section
{
    (void)tableView;
    return self.sectionTitles[section];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    (void)tableView;
    return [self.sections[section] count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kCCCellID forIndexPath:indexPath];
    for (UIView *v in [cell.contentView.subviews copy]) {
        if (v.tag == 200 || v.tag == 201 || v.tag == 202) [v removeFromSuperview];
    }

    CCAppItem *item = self.sections[indexPath.section][indexPath.row];
    cell.textLabel.text = item.name;
    cell.textLabel.font = [UIFont boldSystemFontOfSize:15];
    cell.detailTextLabel.text = CCBytes(item.total);
    cell.detailTextLabel.font = [UIFont boldSystemFontOfSize:15];
    cell.detailTextLabel.textColor = [UIColor colorWithRed:0.08 green:0.45 blue:0.31 alpha:1.0];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.contentView.backgroundColor = item.selected
        ? [UIColor colorWithRed:0.94 green:0.97 blue:0.95 alpha:1.0]
        : [UIColor clearColor];

    UILabel *mark = [[UILabel alloc] initWithFrame:CGRectMake(3, 21, 12, 18)];
    mark.tag = 202;
    mark.font = [UIFont boldSystemFontOfSize:13];
    mark.textColor = [UIColor colorWithRed:0.08 green:0.45 blue:0.31 alpha:1.0];
    mark.text = item.selected ? @"✓" : @"";
    [cell.contentView addSubview:mark];

    CCInfoButton *info = [CCInfoButton buttonWithType:UIButtonTypeInfoDark];
    info.section = indexPath.section;
    info.row = indexPath.row;
    [info addTarget:self action:@selector(infoTapped:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = info;

    CGFloat width = cell.contentView.bounds.size.width;
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(16, 36, MAX(80, width - 120), 16)];
    sub.tag = 200;
    sub.font = [UIFont systemFontOfSize:11];
    sub.textColor = [UIColor secondaryLabelColor];
    sub.text = [NSString stringWithFormat:@"%@ · 缓存 %@ · 临时 %@", item.bundleID, CCBytes(item.caches), CCBytes(item.temp)];
    [cell.contentView addSubview:sub];

    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(16, 59, MAX(40, width - 32), 3)];
    track.tag = 201;
    track.backgroundColor = [UIColor colorWithRed:0.90 green:0.92 blue:0.91 alpha:1.0];
    track.layer.cornerRadius = 1.5;
    UIView *fill = [[UIView alloc] initWithFrame:CGRectMake(0, 0,
        MAX(2, (width - 32) * (double)item.total / (double)self.maxTotal), 3)];
    fill.backgroundColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.38 alpha:1.0];
    fill.layer.cornerRadius = 1.5;
    [track addSubview:fill];
    [cell.contentView addSubview:track];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    CCAppItem *item = self.sections[indexPath.section][indexPath.row];
    item.selected = !item.selected;
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
    [self updateSummary];
}

- (void)infoTapped:(CCInfoButton *)sender
{
    if (sender.section >= (NSInteger)self.sections.count) return;
    NSArray *bucket = self.sections[sender.section];
    if (sender.row >= (NSInteger)bucket.count) return;
    CCAppDetailViewController *detail = [CCAppDetailViewController new];
    detail.item = bucket[sender.row];
    [self.navigationController pushViewController:detail animated:YES];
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
