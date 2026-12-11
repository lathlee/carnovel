#!/usr/bin/env bash
# 在 macOS / Xcode 上把 CacheClean 编成 arm64 的「未签名」（ad-hoc）IPA。
# 签名交给本机的自签工具，务必保留 App Group。
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd "$ROOT"
VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
OUT=${CACHECLEAN_OUT:-"$ROOT/.build"}
IPA=${CACHECLEAN_IPA:-"$ROOT/CacheClean-$VER-unsigned.ipa"}
APP="$OUT/Payload/CacheClean.app"

rm -rf -- "$OUT"
mkdir -p "$APP"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)

# 沙盒访问引擎来自 WQ Files（GPL-3.0-or-later）
xcrun --sdk iphoneos clang -fobjc-arc -fmodules -fmodules-cache-path="$OUT/ModuleCache" \
    -arch arm64 -miphoneos-version-min=26.0 -isysroot "$SDK" -O2 \
    -I"$ROOT/engine" \
    -framework UIKit -framework Foundation -framework Security -framework UniformTypeIdentifiers \
    main.m \
    engine/WQAccess.m engine/WQLaunchServices.m engine/WQLocalization.m engine/WQCore.m \
    -lz -lsqlite3 -o "$APP/CacheClean"

cp Info.plist "$APP/Info.plist"

# App Icon：从单张 1024 PNG 编成 asset catalog
ICON_CATALOG="$OUT/Icons.xcassets"
mkdir -p "$ICON_CATALOG/AppIcon.appiconset"
cp icon.png "$ICON_CATALOG/AppIcon.appiconset/icon.png"
cat > "$ICON_CATALOG/Contents.json" <<'JSON'
{ "info" : { "author" : "xcode", "version" : 1 } }
JSON
cat > "$ICON_CATALOG/AppIcon.appiconset/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
xcrun actool "$ICON_CATALOG" --compile "$APP" --platform iphoneos \
    --minimum-deployment-target 26.0 --target-device iphone --target-device ipad \
    --app-icon AppIcon --output-partial-info-plist "$OUT/icon-info.plist" \
    --errors --warnings --output-format human-readable-text >/dev/null
/usr/libexec/PlistBuddy -c 'Merge '"$OUT"'/icon-info.plist' "$APP/Info.plist" >/dev/null
plutil -convert binary1 "$APP/Info.plist"

# ad-hoc 签名只为带上 App Group；用户自签时会替换签名，但必须保留 App Group
codesign -f -s - --entitlements entitlements.plist "$APP"
codesign --verify --strict "$APP"
codesign -d --entitlements :- "$APP" 2>&1 | grep -q 'group.com.lath.cacheclean'

(cd "$OUT" && zip -qry "$IPA" Payload)
unzip -tqq "$IPA"
echo "wrote $IPA"
