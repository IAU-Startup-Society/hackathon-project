# Live 2.0 on-device model (not committed)

`scripts/fetch-live-models.sh` downloads Apple's Core ML conversion of DETR ResNet-50 semantic segmentation
(`DETRResnet50SemanticSegmentationF16P8.mlpackage`, upstream facebookresearch/detr, Apache-2.0), verifies its SHA-256 and
unpacks it here. This folder is a synchronized Xcode folder: the app compiles the model when it is present and builds
without it (Lens then shows "Live detection not installed"). See `docs/live-2/01-research-and-model-selection.md`.
