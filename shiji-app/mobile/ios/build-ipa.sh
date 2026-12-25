#!/usr/bin/env bash
# 在 macOS + Xcode 上生成未签名真机 IPA（与 CI 的 iOS job 流程一致）。
# 用法：cd shiji-app/mobile/ios && ./build-ipa.sh
# 可选环境变量：OUT_IPA=/输出路径/Shiji-iOS-unsigned.ipa
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "缺少 xcodebuild：请在 macOS 上安装 Xcode。" >&2
  exit 1
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "缺少 xcodegen：先执行 brew install xcodegen" >&2
  exit 1
fi

xcodegen generate
rm -rf build
xcodebuild -project Shiji.xcodeproj -scheme Shiji -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build

APP="build/Build/Products/Release-iphoneos/Shiji.app"
APPEX="$APP/PlugIns/ShijiWidget.appex"
test -d "$APPEX" || { echo "缺少 widget 扩展：$APPEX" >&2; exit 1; }
app_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
app_exec=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")
ext_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APPEX/Info.plist")
ext_exec=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APPEX/Info.plist")
test -n "$ext_exec"
test -x "$APP/$app_exec"
test -x "$APPEX/$ext_exec"
test "$ext_id" = "$app_id.widget"
app_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")
echo "app=$app_id ($app_exec) $app_version appex=$ext_id ($ext_exec) OK"

OUT1="${OUT_IPA:-$(cd ../../.. && pwd)/Shiji-iOS-unsigned.ipa}"
rm -rf build/ipa
mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/Shiji.app
rm -f "$OUT1"
(cd build/ipa && zip -qry "$OUT1" Payload)
echo "IPA: $OUT1 ($(stat -f%z "$OUT1") bytes)"
