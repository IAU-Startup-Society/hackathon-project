#!/bin/sh
# Copies Documents/LiveMetrics from the phone and prints a summary (summarize-metrics.py).
set -eu
app="$(cd "$(dirname "$0")/../.." && pwd)"
device="${DEVICE:-46F68FC8-82CA-526D-9849-5206BF886B32}"
id="${BUNDLE_ID:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/DerivedData/live2dev/Build/Products/Demo-iphoneos/AccessLens.app/Info.plist")}"
out="${1:-$app/../accesslens-backend/var/eval/device-metrics}"
mkdir -p "$out"
xcrun devicectl device copy from --device "$device" --domain-type appDataContainer --domain-identifier "$id" \
  --source Documents/LiveMetrics --destination "$out"
python3 -I "$app/scripts/live-eval/summarize-metrics.py" "$out"
