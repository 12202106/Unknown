#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/.build/products/Release-iphoneos/Luma.app"
info="$app/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw "$info")" = studio.luma.editor
test "$(plutil -extract CFBundleExecutable raw "$info")" = Luma
test "$(plutil -extract DTPlatformName raw "$info")" = iphoneos
test "$(plutil -extract MinimumOSVersion raw "$info")" = 26.5
test -x "$app/Luma"
xcrun lipo "$app/Luma" -verify_arch arm64
xcrun vtool -show-build "$app/Luma" | grep -Eq 'platform[[:space:]]+IOS[[:space:]]*$'
test ! -e "$app/embedded.mobileprovision"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
ditto --norsrc "$app" "$stage/Payload/Luma.app"
ipa=Luma-unsigned.ipa
ditto -c -k --norsrc --keepParent "$stage/Payload" "$stage/$ipa"
unzip -tq "$stage/$ipa"
unzip -p "$stage/$ipa" Payload/Luma.app/Luma | cmp - "$app/Luma"
mv "$stage/$ipa" "$ipa"
shasum -a 256 "$ipa" | tee "$ipa.sha256"
