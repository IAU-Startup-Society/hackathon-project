# 01 — Research and model selection

> **Research date:** 2026-11-28 · Sources fetched that day unless marked. Measurements were made on this Mac (Apple M4, macOS 26.5.1) and the iOS Simulator; **none on an iPhone**.

## 1. Requirements for the on-device model

Per-instance (or per-region) **pixel masks**, classes that include chairs/furniture/bags and ideally **floor** (to tell "on the walkway" from "beside it"), Core ML on iOS 18, real-time-ish on an A15 (iPhone 13, the only available device), a licence compatible with shipping inside the app, and no fake weights.

## 2. Candidates

### 2.1 Apple Vision `VNGenerateForegroundInstanceMaskRequest` (iOS 17+, built in) — **rejected, measured**

Class-agnostic "subject lifting" masks; no download, no licence issue. Doc: <https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest> (page did not render text through the fetch tool; behaviour measured instead).

Measured on 9 real T Blok frames (harness `accesslens-app/scripts/live-eval/foreground-mask-photos.swift`): **no instances on 7/9 frames**, including the walkway frame with two chairs; one merged region on the other two. ~210–260 ms first call on the M4. It is built for one salient subject, not for scene obstacles.

### 2.2 DETR ResNet-50 semantic segmentation (Apple Core ML conversion) — **chosen**

- Source: Apple model gallery <https://developer.apple.com/machine-learning/models/> → `DETRResnet50SemanticSegmentationF16P8.mlpackage` (43.1 MB; F16 85.5 MB). Download `https://ml-assets.apple.com/coreml/models/Image/Segmentation/DETR/DETRResnet50SemanticSegmentationF16P8.mlpackage.zip`, **SHA-256 `9436f344d7e935ef8f54025a43e760888a058ab9192f18248c3745d25fced4a7`**, 40,257,844 bytes (recorded in `accesslens-app/scripts/fetch-live-models.sh`).
- Upstream: <https://github.com/facebookresearch/detr> — Apache-2.0 (LICENSE page reachable; the model's own metadata states "Apache 2. Please, see the original model…"). Apple's gallery page shows no separate licence text. **Status: permissive; redistribution inside the app is compatible with Apache-2.0 (keep the notice).** Not legal advice; listed for founder review in 06.
- I/O (read from the model): input `image` colour 448×448; output `semanticPredictions` Int32 448×448 class indices; 201 COCO-panoptic labels in `com.apple.coreml.model.preview.params` (things: person, chair, couch, bench, dining table, backpack, handbag, suitcase, potted plant…; stuff: `floor (other)`, `floor (wood)`, `rug`, `pavement`, `stairs`, `door`, walls, ceiling…).
- Apple's published latency: iPhone 16 Pro 32 ms (F16P8), iPhone 15 Pro Max 39 ms (F16); **iPad Pro 4th gen 1224 ms for F16P8** — older chips can be very slow with the palettised weights. No A15 number is published → **must be measured on the iPhone 13** (risk R-02).
- Measured on the M4 (chairs-walkway frame, warm): ANE ≈ 30 ms, `.all` ≈ 35 ms, GPU ≈ 80 ms, CPU ≈ 109 ms; first call 100–2700 ms (load/compile). Class output identical across compute units (floor 72.8 %, chair 4.9 %). iOS Simulator (Debug, CPU): ≈ 950–1440 ms per photo.
- Quality on real frames (visual check of overlays): chair silhouettes with leg gaps, staircase silhouette, clean floor region. Errors seen: a coat on the wall labelled `bed`/`towel`, a long corridor wall labelled `train`, an elevator labelled `refrigerator`. Semantic, not instance: **touching chairs merge into one region** (connected components give instances otherwise).

### 2.3 Ultralytics YOLO26n-seg — **not shipped (licence blocker), adapter seam kept**

- Repos: <https://github.com/ultralytics/yolo26>, <https://github.com/ultralytics/ultralytics>; Core ML export example <https://huggingface.co/mickeyvanolst/yolo-coreml>; Qualcomm AI Hub lists the model as AGPL-3.0 and not directly downloadable <https://aihub.qualcomm.com/models/yolo26_seg> (search results, 2026-11-28).
- Weights and exports are **AGPL-3.0**; the commercial "Enterprise" licence removes that, price not public. Shipping it in a closed app would trigger AGPL obligations. **Blocker → founder/legal decision (D-L2-03).** The code has a `SegmentationModelAdapter` protocol; a YOLO adapter (outputs `[1, 4+80+32, N]` + protos `[1,32,160,160]`, NMS and mask decode) is P2 and only after the licence is settled.

### 2.4 DeepLabV3 (Apple gallery, MobileNetV2, 8.6/4.3/2.3 MB) — fallback, not used

PASCAL VOC 21 classes (chair, sofa, dining table, bottle, potted plant, person…), **no floor class** → cannot do the floor-contact reasoning. Upstream TensorFlow models (Apache-2.0). Keep as a fallback if DETR is too slow on the A15.

### 2.5 Depth Anything V2 Small (Apple gallery, 19–50 MB) — candidate for Tier B relative depth (P1/P2)

Apple: 26 ms on iPhone 16 Pro. Relative (not metric) depth; could support geometry-based unknown-obstacle detection on non-LiDAR phones. Not integrated. Licence of the *Small* model must be checked upstream before use (not done).

## 3. Cloud model

`gemini-3.5-flash-lite` (existing config) answered 12/12 structured calls with the new schema on 2026-11-28, median ≈ 1.7 s from the Mac. Pricing used for estimates: $0.30 / $2.50 per M input/output tokens from the repo's price table (`GEMINI_PRICING`, 03 §4.1 of the main docs) — **not re-verified today**. Coordinate convention `box_2d = [ymin, xmin, ymax, xmax]` on 0–1000 (as already used by the keyframe adapter) mapped server-side to `[x0, y0, x1, y1]` 0–1.

## 4. Apple platform facts relied on (not re-fetched today; from the main docs 03/09 and code)

`ARFrame.capturedImage` (sensor orientation), `ARFrame.displayTransform(for:viewportSize:)` (normalised image → normalised view, aspect fill), `ARCamera.intrinsics`, `ARView.raycast(from:allowing:alignment:)` with `.existingPlaneGeometry` / `.estimatedPlane`, `frameSemantics.sceneDepth` only on LiDAR devices. The transform chain is unit-tested with synthetic transforms; **device verification is pending**.

## 5. Decision

DETR F16P8 via Core ML + Vision, behind `SegmentationModelAdapter`, delivered by a verified fetch script into a synchronized Xcode folder (builds without it; the Lens says "Live detection not installed"). Gemini stays the semantic layer at low frequency. See DECISIONS.md D-L2-01…04.

## 6. Licence verification of the distributed file (2026-11-28)

| Check | Finding |
|---|---|
| Package metadata (`model.mlmodel`) | "Apache 2. Please, see the original model for details: https://huggingface.co/facebook/detr-resnet-50-panoptic"; author line cites Carion et al. |
| Upstream model card | `facebook/detr-resnet-50-panoptic` — licence tag apache-2.0; trained on COCO 2017 panoptic |
| Apple's Hugging Face distribution of the same conversion family | `apple/coreml-detr-semantic-segmentation` — apache-2.0 (lists F32/F16; P8 quantised variants mentioned without file names) |
| Code licence | `facebookresearch/detr` LICENSE = Apache-2.0 (SPDX via GitHub API), "Copyright 2020 - present, Facebook, Inc."; **no NOTICE file** in the repo |
| Obligations (Apache-2.0 §4) | ship a copy of the licence ✔ (`AccessLens/LiveModels/THIRD-PARTY-NOTICES.txt`, bundled); keep attribution ✔ (notice + in-app *About live detection*); state modifications — the conversion/quantisation is Apple's and stated; AccessLens does not modify the file ✔; no NOTICE to propagate |

Not legal advice; COCO annotations (CC BY 4.0) concern the training data, not the shipped weights.

## 7. Actual label taxonomy (from the model metadata)

201 slots, 133 named (COCO-panoptic). **Present and used:** chair, couch, bench, dining table / table, backpack, handbag, suitcase, cardboard, potted plant, bicycle, motorcycle, person, stairs, door, fire hydrant; walkable: floor (wood/other), rug, pavement, road, gravel, dirt, sand, grass, platform, playingfield, railroad, snow; small things counted only when on the floor: bottle, cup, book, umbrella, sports ball, teddy bear, frisbee, kite. **Absent:** cable, threshold, curb, ramp, handrail, box (only "cardboard"), bin, cart, narrow passage, wet/uneven surface, step. These can only come from the cloud prompt (as coded hints without outlines) — stated in the app's *About live detection* sheet.
