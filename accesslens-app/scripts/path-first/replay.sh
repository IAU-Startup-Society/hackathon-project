#!/bin/sh
# AccessLens 3.0 path-first replay (docs/path-first/01 §2): builds the shipping SpatialKit/Domain sources for macOS and
# replays still frames through segmentation → instances → ground grid → image passage, writing diagnostic PNGs and
# summary.json into <outdir>. Needs the model (scripts/fetch-live-models.sh). Frames may show people: keep <outdir>
# outside the repository. Usage: scripts/path-first/replay.sh <outdir> <image>...
set -eu
app="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; shift
mkdir -p "$out/build"
b="$out/build"
src="$app/AccessLensKit/Sources"
xcrun coremlcompiler compile "$app/AccessLens/LiveModels/DETRResnet50SemanticSegmentationF16P8.mlpackage" "$b" >/dev/null
swiftc -emit-library -emit-module -module-name Domain -parse-as-library -o "$b/libDomain.dylib" \
  -emit-module-path "$b/Domain.swiftmodule" "$src"/Domain/*.swift
sk=$(ls "$src"/SpatialKit/SpatialKit.swift "$src"/SpatialKit/Geometry/*.swift "$src"/SpatialKit/Capture/UprightJPEGEncoder.swift \
  "$src"/SpatialKit/Live/*.swift "$src"/SpatialKit/Path/*.swift | grep -v LiveVisionPipeline)
# shellcheck disable=SC2086
swiftc -emit-library -emit-module -module-name SpatialKit -parse-as-library -I "$b" -L "$b" -lDomain \
  -o "$b/libSpatialKit.dylib" -emit-module-path "$b/SpatialKit.swiftmodule" $sk
swiftc -O -I "$b" -L "$b" -lDomain -lSpatialKit -Xlinker -rpath -Xlinker "$b" -o "$b/replay" "$app/scripts/path-first/replay.swift"
"$b/replay" "$b/DETRResnet50SemanticSegmentationF16P8.mlmodelc" "$out" "$@"
