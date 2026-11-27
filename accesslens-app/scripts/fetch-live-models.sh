#!/bin/sh
# Live 2.0: fetch the on-device segmentation model into AccessLens/LiveModels (gitignored), verify, unpack.
# Source: https://developer.apple.com/machine-learning/models/ (DETR ResNet-50 Semantic Segmentation, F16P8).
# Upstream: https://github.com/facebookresearch/detr (Apache-2.0). Model metadata states "Apache 2".
# Re-run is idempotent. Rebuild the app afterwards.
set -eu
here="$(cd "$(dirname "$0")/.." && pwd)"
dest="$here/AccessLens/LiveModels"
name="DETRResnet50SemanticSegmentationF16P8"
url="https://ml-assets.apple.com/coreml/models/Image/Segmentation/DETR/$name.mlpackage.zip"
sha="9436f344d7e935ef8f54025a43e760888a058ab9192f18248c3745d25fced4a7" # recorded 2026-11-28 (40,257,844 bytes)

if [ -d "$dest/$name.mlpackage" ]; then
  echo "Already present: $dest/$name.mlpackage"
  exit 0
fi
tmp="$(mktemp -d)"
echo "Downloading $url"
curl -fL --retry 2 -o "$tmp/model.zip" "$url"
got="$(shasum -a 256 "$tmp/model.zip" | cut -d' ' -f1)"
if [ "$got" != "$sha" ]; then
  echo "SHA-256 mismatch: expected $sha, got $got. Not installing." >&2
  exit 1
fi
mkdir -p "$tmp/unzipped"
unzip -q "$tmp/model.zip" -d "$tmp/unzipped" -x "__MACOSX/*"
mv "$tmp/unzipped/$name.mlpackage" "$dest/"
echo "Installed $dest/$name.mlpackage — rebuild the app."
