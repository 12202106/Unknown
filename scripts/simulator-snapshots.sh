#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/products/Release-iphonesimulator/Luma.app
test -d "$app"
mkdir -p .build/screens
xcrun simctl list devices available -j > .build/simulators.json
python3 - <<'PY' > .build/devices.tsv
import json,re
devices=json.load(open('.build/simulators.json'))['devices']
valid=[]
for key,items in devices.items():
    match=re.search(r'iOS-(\d+)-(\d+)',key)
    if not match: continue
    version=tuple(map(int,match.groups()))
    if version<(26,5): continue
    valid.extend((version,item) for item in items)
for kind, preferred in [('iPhone','iPhone 17 Pro'),('iPad','iPad Pro 11')]:
    candidates=[(not it['name'].startswith(preferred),it['name'],it['udid']) for ver,it in valid if it['name'].startswith(kind)]
    if candidates:
        _,name,udid=min(candidates)
        print(kind,udid,name,sep='\t')
PY
if ! test -s .build/devices.tsv; then
  xcrun simctl list runtimes
  echo "No iOS 26.5 or newer simulator available"
  exit 1
fi
while IFS=$'\t' read -r kind device name; do
    if [[ -n "${1:-}" && "$kind" != "$1" ]]; then continue; fi
    echo "Capturing $name"
    codesign --force --sign - --timestamp=none "$app"
    xcrun simctl bootstatus "$device" -b
    xcrun simctl install "$device" "$app"
    xcrun simctl status_bar "$device" override --time 09:41 --batteryState charged --batteryLevel 100
    if [[ $kind == iPhone ]]; then
        scenes=(adjust curve filters film crop tools layers switch-tabs landscape-curve)
    else
        scenes=(landscape-curve landscape-color)
    fi
    for scene in "${scenes[@]}"; do
        prefix="$PWD/.build/screens/$kind-$scene"
        launch=$(xcrun simctl launch --stdout="$prefix.out" --stderr="$prefix.err"  --terminate-running-process "$device" studio.luma.editor -LumaScene "$scene" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN)
        echo "$launch"
        if [[ $scene == switch-tabs ]]; then
            sleep 2
            xcrun simctl io "$device" recordVideo --codec=h264 --force "$prefix.mp4" &
            recorder=$!
            for ((attempt=0; attempt<45; attempt++)); do
                if grep -q 'TabTrace end' "$prefix.err"; then break; fi
                sleep 1
            done
            kill -INT "$recorder" 2>/dev/null || true
            wait "$recorder" || echo "Screen recording unavailable"
            cat "$prefix.err"
            python3 Tests/check-tab-switch.py "$prefix.err"
        else
            sleep 8
            xcrun simctl io "$device" screenshot "$prefix.png"
        fi
        if ! kill -0 "${launch##* }" 2>/dev/null; then
            sleep 4
            tail -60 "$prefix.err" || true
            find "$HOME/Library/Logs/DiagnosticReports" -name 'Luma*.ips' -exec cp {} .build/screens/ \; || true
            xcrun simctl spawn "$device" log show --last 2m --style compact --predicate 'process == "Luma" OR eventMessage CONTAINS "studio.luma.editor"' | tail -100 > "$prefix.log" || true
            exit 1
        fi
        # simctl captures the iPhone's physical framebuffer even for landscapeRight.
        if [[ $kind == iPhone && $scene == landscape-* ]]; then
            dimensions=$(sips -g pixelWidth -g pixelHeight "$prefix.png")
            width=$(awk '/pixelWidth:/{print $2}' <<< "$dimensions")
            height=$(awk '/pixelHeight:/{print $2}' <<< "$dimensions")
            if ((height > width)); then sips -r 270 "$prefix.png" >/dev/null; fi
        fi
    done
    xcrun simctl status_bar "$device" clear
    xcrun simctl shutdown "$device"
done < .build/devices.tsv
