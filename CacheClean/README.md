# CacheClean（缓存清理）

iPhone 14 Plus / iOS 27 用的极简缓存清理 App：

1. 「扫描」列出各 App 的 `Library/Caches` 与 `tmp` 占用，按大小排序；
2. 勾选要清理的 App（默认勾选 ≥50MB），支持搜索；
3. 「清理所选」一次删掉，完成后自动重新扫描。

## 原理与兼容性

沙盒访问引擎来自 [WQ Files](https://github.com/kolbicz/WQFiles)（GPL-3.0-or-later），
基于 [worse_query](https://github.com/forcequitOS/worse_query)（Taj C / forcequit）。
非越狱、无内核漏洞，但**必须带 App Group 权限**。

- 支持 iOS 26.0 – 27.2.x / 27.3 beta 1。
- **iOS 27.3 beta 2（24C5049d）及更高版本已被 Apple 修补**，本 App 会扫描不到其他容器。

## 签名（重要）

IPA 是 ad-hoc 签名的「未签名」包，需要用你自己的方式重签：

- 推荐：SideStore / AltStore 添加 AltSource
  `https://raw.githubusercontent.com/lathlee/carnovel/cacheclean-build/ci-logs/source.json`
  然后安装 —— 源里声明了 `com.apple.security.application-groups`，会自动带上 App Group。
- 也可以下载 IPA 自己签，但**必须保留 App Group entitlement**。
  免费 Apple ID 用 Sideloadly 可能会丢掉 App Group；此时 App 会提示「缺少 App Group」。

自签后打开 App，左上角「日志」能看到实际拿到的 App Group。

## 构建

CI 自动构建：`https://raw.githubusercontent.com/lathlee/carnovel/cacheclean-build/ci-logs/last-build.md`

本地 macOS + Xcode：

```bash
cd CacheClean
./build.sh          # 产出 CacheClean-1.0.0-unsigned.ipa
```

## 许可

GPL-3.0-or-later。引擎源码见 `engine/`，许可证见 `LICENSE`。
