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
    echo "Capturing $name"
    xcrun simctl bootstatus "$device" -b
    xcrun simctl install "$device" "$app"
    xcrun simctl status_bar "$device" override --time 09:41 --batteryState charged --batteryLevel 100
    if [[ $kind == iPhone ]]; then
        scenes=(adjust filters crop tools layers landscape-curve)
    else
        scenes=(landscape-curve landscape-color)
    fi
    for scene in "${scenes[@]}"; do
        launch=$(xcrun simctl launch --terminate-running-process "$device" studio.luma.editor -LumaScene "$scene" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN)
        echo "$launch"
        sleep 5
        kill -0 "${launch##* }"
        xcrun simctl io "$device" screenshot ".build/screens/$kind-$scene.png"
    done
    xcrun simctl status_bar "$device" clear
    xcrun simctl shutdown "$device"
done < .build/devices.tsv
