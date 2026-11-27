#!/bin/sh
# Live 2.0 device session (iPhone 13): build the Demo app, install it, launch it with metrics recording on.
# Afterwards run pull-metrics.sh. Needs: phone connected + unlocked + Developer Mode, Config/*.local.xcconfig set,
# scripts/fetch-live-models.sh run once, backend on :3310 behind the tunnel.
set -eu
app="$(cd "$(dirname "$0")/../.." && pwd)"
device="${DEVICE:-46F68FC8-82CA-526D-9849-5206BF886B32}"
dd="$app/DerivedData/live2dev"
state="$(xcrun devicectl list devices 2>/dev/null | grep "$device" || true)"
case "$state" in *available*paired*|*connected*) ;; *) echo "Device $device not connected: $state" >&2; exit 2;; esac
xcodebuild -project "$app/AccessLens.xcodeproj" -scheme "AccessLens Demo" -destination "id=$device" \
  -derivedDataPath "$dd" -skipPackagePluginValidation -allowProvisioningUpdates build | tail -1
bundle="$dd/Build/Products/Demo-iphoneos/AccessLens.app"
xcrun devicectl device install app --device "$device" "$bundle"
id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$bundle/Info.plist")"
xcrun devicectl device process launch --device "$device" --terminate-existing "$id" -ALLiveMetrics YES
echo "Launched $id with metrics recording. Run the checklist (docs/live-2/07 §4), then scripts/live-eval/pull-metrics.sh"
