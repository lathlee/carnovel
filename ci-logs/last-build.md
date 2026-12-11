# CacheClean 最后一次构建

- 结果: **success**
- 提交: `fe9272d03afc7c95712badd7f34e5df857532a7f`
- 时间: 2026-12-11 07:16:14 UTC

## 错误摘要

```
```

## 完整日志（末尾 2500 行）

```
main.m:362:84: warning: 'UIBarButtonItemStyleDone' is deprecated: first deprecated in iOS 26.0 [-Wdeprecated-declarations]
  362 |     UIBarButtonItem *scan = [[UIBarButtonItem alloc] initWithTitle:@"扫描" style:UIBarButtonItemStyleDone
      |                                                                                  ^~~~~~~~~~~~~~~~~~~~~~~~
      |                                                                                  UIBarButtonItemStyleProminent
/Applications/Xcode_26.6.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk/System/Library/Frameworks/UIKit.framework/Headers/UIBarButtonItem.h:34:5: note: 'UIBarButtonItemStyleDone' has been explicitly marked deprecated here
   34 |     UIBarButtonItemStyleDone API_DEPRECATED_WITH_REPLACEMENT("UIBarButtonItemStyleProminent", ios(2.0, 26.0)) = UIBarButtonItemStyleProminent,
      |     ^
main.m:368:91: warning: 'UIBarButtonItemStyleDone' is deprecated: first deprecated in iOS 26.0 [-Wdeprecated-declarations]
  368 |     UIBarButtonItem *clean = [[UIBarButtonItem alloc] initWithTitle:@"清理所选" style:UIBarButtonItemStyleDone
      |                                                                                       ^~~~~~~~~~~~~~~~~~~~~~~~
      |                                                                                       UIBarButtonItemStyleProminent
/Applications/Xcode_26.6.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk/System/Library/Frameworks/UIKit.framework/Headers/UIBarButtonItem.h:34:5: note: 'UIBarButtonItemStyleDone' has been explicitly marked deprecated here
   34 |     UIBarButtonItemStyleDone API_DEPRECATED_WITH_REPLACEMENT("UIBarButtonItemStyleProminent", ios(2.0, 26.0)) = UIBarButtonItemStyleProminent,
      |     ^
main.m:742:60: warning: 'mainScreen' is deprecated: first deprecated in iOS 26.0 - Use a UIScreen instance found through context instead (i.e, view.window.windowScene.screen), or for properties like UIScreen.scale with trait equivalents, use a traitCollection found through context. [-Wdeprecated-declarations]
  742 |     self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
      |                                                            ^
/Applications/Xcode_26.6.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk/System/Library/Frameworks/UIKit.framework/Headers/UIScreen.h:57:49: note: property 'mainScreen' is declared deprecated here
   57 | @property(class, nonatomic, readonly) UIScreen *mainScreen API_DEPRECATED("Use a UIScreen instance found through context instead (i.e, view.window.windowScene.screen), or for properties like UIScreen.scale with trait equivalents, use a traitCollection found through context.", ios(2.0, 26.0), tvos(9.0, 26.0), visionos(1.0, 26.0)) API_UNAVAILABLE(watchos);
      |                                                 ^
/Applications/Xcode_26.6.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk/System/Library/Frameworks/UIKit.framework/Headers/UIScreen.h:57:49: note: 'mainScreen' has been explicitly marked deprecated here
main.m:742:37: warning: 'initWithFrame:' is deprecated: first deprecated in iOS 26.0 - Use init(windowScene:) instead. [-Wdeprecated-declarations]
  742 |     self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
      |                                     ^
/Applications/Xcode_26.6.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk/System/Library/Frameworks/UIKit.framework/Headers/UIWindow.h:27:1: note: 'initWithFrame:' has been explicitly marked deprecated here
   27 | - (instancetype)initWithFrame:(CGRect)frame NS_DESIGNATED_INITIALIZER API_DEPRECATED("Use init(windowScene:) instead.", ios(2.0, 26.0), tvos(9.0, 26.0), visionos(1.0, 26.0)) API_UNAVAILABLE(watchos);
      | ^
4 warnings generated.
wrote /Users/runner/work/_temp/CacheClean-1.2.1-unsigned.ipa
```
