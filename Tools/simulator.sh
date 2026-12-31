#!/bin/bash
# CI only. Run from the repository root on a fresh macOS runner.
set -euo pipefail

step="select an iPhone simulator"
trap 'echo "::error::Simulator smoke test could not $step (line $LINENO)" >&2' ERR
udid=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
candidates = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    match = re.search(r"\.iOS-([0-9-]+)$", runtime)
    if not match:
        continue
    version = tuple(map(int, match.group(1).split("-")))
    for device in devices:
        if version[0] >= 17 and device["name"].startswith("iPhone") and device.get("isAvailable", True):
            candidates.append((version, device["state"] == "Booted", device["name"], device["udid"]))
if not candidates:
    sys.exit("No available iPhone simulator with iOS 17 or later")
version, booted, name, udid = max(candidates)
print(name, "iOS", ".".join(map(str, version)), file=sys.stderr)
print(udid)
')

step="boot the selected simulator"
xcrun simctl bootstatus "$udid" -b
bundle=com.widgettest.demo
if xcrun simctl get_app_container "$udid" "$bundle" data >/dev/null 2>&1; then
    echo "::error::Use a clean simulator. Dayframe is already installed." >&2
    exit 1
fi

# Override the unsigned device setting only for the separate Debug build.
# Xcode selects the local simulator signature without a development team.
step="build Dayframe for the simulator"
xcodebuild -quiet -project WidgetTest.xcodeproj -scheme WidgetTest \
    -configuration Debug -sdk iphonesimulator \
    -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath build-simulator \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Automatic SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG build

step="install the simulator build"
app=build-simulator/Build/Products/Debug-iphonesimulator/WidgetTest.app
test -d "$app/PlugIns/WidgetTestExtension.appex"
xcrun simctl install "$udid" "$app"
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
folder="$container/Documents/Smoke"
step="launch Dayframe"
xcrun simctl launch "$udid" "$bundle" -DayframeSmoke

step="collect Dayframe smoke results"
mkdir -p Smoke
deadline=$((SECONDS + 120))
while (( SECONDS < deadline )); do
    if [[ -s "$folder/result.txt" ]]; then break; fi
    sleep 1
done
shopt -s nullglob
for image in "$folder"/*.png; do
    cp "$image" Smoke/
done
if [[ ! -s "$folder/result.txt" ]]; then
    echo "::error::Dayframe did not write a result in 120 seconds. Check app launch and the smoke entry point." >&2
    exit 1
fi
cp "$folder/result.txt" Smoke/
cat Smoke/result.txt
if ! grep -q 'PASS' Smoke/result.txt; then
    echo "::error::Dayframe reported a simulator test failure." >&2
    exit 1
fi
