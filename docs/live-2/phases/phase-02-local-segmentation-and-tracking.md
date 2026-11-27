# Phase 02 — On-device segmentation and tracking

**Priority:** P0 · **Status:** code DONE; Mac + Simulator verified; iPhone latency NOT measured · **Updated:** 2026-11-28

**Objective.** Real per-object pixel masks on the phone, stable over time, aligned with the view.

**Evidence.** 01 §2: Apple foreground masks failed (0 instances on 7/9 frames); DETR segmented chairs with leg gaps, floor and stairs on real frames; M4 ANE ≈ 30 ms.

**Tasks / done.**
- [x] Model provenance + reproducible fetch (`scripts/fetch-live-models.sh`, SHA-256), synchronized folder, codegen off
- [x] `SegmentationModelAdapter` + `CoreMLSemanticSegmenter` (Vision, scale-fill, orientation, stride-aware decode) + `SegmentationEngine` on its own queue
- [x] Instances: per-label 4-connected components, size filter, floor contact, footprint, unknown-label rules (`InstanceExtraction.swift`)
- [x] Contours keep holes (leg gaps) (`MaskContour`)
- [x] Tracker: stable ids, rotation-predicted association, class compatibility, confirm after 2 hits, expiry (3 misses / 0.9 s / left view / new session) (`ObjectTracker.swift`)
- [x] Transform chain upright → sensor → homography → displayTransform → view, unit-tested (`OverlayProjection.swift`)
- [x] Thermal adaptation (0.5 s at serious; stop at critical)
- [ ] Benchmark compute units on the iPhone 13 (`.all` default); decide F16P8 vs F16
- [ ] Front camera: not supported (Lens uses the back camera only) — no mirroring path needed

**Acceptance.** One mask per instance region ✅ (touching same-class objects merge — documented); no stale mask after one missed frame (tracks hidden at `consecutiveMisses > 0`) ✅ tests; transform tests ✅; 5–12 Hz on device ⏳.

**Fallback.** DeepLabV3 adapter (no floor) or lower rate. **Risks.** R-02, R-03.

**Stabilisation pass (2026-11-28).** Fragment merging (≤ 2 % gap), world-space floor smoothing, hysteresis (2 frames), adaptive pacing, compute-unit choice + on-device benchmark, metrics recorder. Evaluation on 11 labelled frames: recall 63 % strict / 79 % lenient (05 §2). Taxonomy checked against the model metadata (01 §7). Device latency still **not measured**.
