#!/bin/sh
# Live 2.0: builds the shipping SpatialKit/Domain sources natively for macOS and runs evaluate.swift on the labelled
# frames (docs/live-2/eval/annotations.json). Needs the model (scripts/fetch-live-models.sh) and the frames under
# accesslens-backend/var/storage/media (gitignored). Usage: scripts/live-eval/run-eval.sh [outdir]
set -eu
app="$(cd "$(dirname "$0")/../.." && pwd)"
repo="$(cd "$app/.." && pwd)"
out="${1:-$(mktemp -d)}"
mkdir -p "$out"
src="$app/AccessLensKit/Sources"
xcrun coremlcompiler compile "$app/AccessLens/LiveModels/DETRResnet50SemanticSegmentationF16P8.mlpackage" "$out" >/dev/null
swiftc -emit-library -emit-module -module-name Domain -parse-as-library -o "$out/libDomain.dylib" \
  -emit-module-path "$out/Domain.swiftmodule" "$src"/Domain/*.swift
sk=$(ls "$src"/SpatialKit/SpatialKit.swift "$src"/SpatialKit/Geometry/*.swift "$src"/SpatialKit/Capture/UprightJPEGEncoder.swift \
  "$src"/SpatialKit/Live/*.swift "$src"/SpatialKit/Path/*.swift | grep -v LiveVisionPipeline)
# shellcheck disable=SC2086
swiftc -emit-library -emit-module -module-name SpatialKit -parse-as-library -I "$out" -L "$out" -lDomain \
  -o "$out/libSpatialKit.dylib" -emit-module-path "$out/SpatialKit.swiftmodule" $sk
swiftc -O -I "$out" -L "$out" -lDomain -lSpatialKit -Xlinker -rpath -Xlinker "$out" -o "$out/evaluate" "$app/scripts/live-eval/evaluate.swift"
"$out/evaluate" "$repo/docs/live-2/eval/annotations.json" "$repo/accesslens-backend/var/storage/media" \
  "$out/DETRResnet50SemanticSegmentationF16P8.mlmodelc"
