# Live 2.0 — Decisions

| ID | Date | Decision | Why / trade-off | Status |
|---|---|---|---|---|
| D-L2-01 | 2026-11-28 | On-device model = Apple's Core ML **DETR ResNet-50 semantic segmentation F16P8**, behind `SegmentationModelAdapter` | Only verified, permissively licensed option with chairs **and floor/stairs** classes; Apple foreground masks found nothing in 7/9 real frames; DeepLabV3 lacks floor | Made (engineering); device latency pending |
| D-L2-02 | 2026-11-28 | Deliver the model with `scripts/fetch-live-models.sh` (SHA-256 pinned) into a gitignored **synchronized folder**, not in git | 43 MB binary; build must work without it; provenance recorded | Made — founder approved DETR 2026-11-28; notices per D-L2-15 |
| D-L2-03 | 2026-11-28 | **Do not ship YOLO26n-seg** (AGPL-3.0 weights/exports) | Closed app + AGPL = obligations; enterprise licence unpriced | Founder confirmed 2026-11-28: keep YOLO out |
| D-L2-04 | 2026-11-28 | Live cloud uses a new **stateless** route `POST /v1/live/frames`, not the keyframe route | Keyframe route stores media/rows per call (wrong for frames every 3 s); live results are ephemeral | Made |
| D-L2-05 | 2026-11-28 | Live cloud frames need a **separate opt-in**; on-device scanning needs none | Existing consent promised "one photo when you tap Analyze"; do not stretch it silently | Made |
| D-L2-06 | 2026-11-28 | Model returns **codes only**; the app writes every sentence | Keeps prompt-injection posture of `kf-2026.11-1`; EN/TR wording controlled | Made |
| D-L2-07 | 2026-11-28 | Final classification is deterministic Swift (`TraversabilityEngine`); cloud only refines path relation when there is no metric geometry | Testable, explainable; LLM cannot erase a local detection | Made |
| D-L2-08 | 2026-11-28 | **Red** = known class (or cloud-corroborated unknown) + floor contact raycast to a plane + in corridor + ≥ 2 hits + tracking normal. Everything weaker is amber/neutral | Avoid overclaiming; "unknown ≠ clear" | Made |
| D-L2-09 | 2026-11-28 | Corridor width = the person's own `aidClearWidthCm`, else a 0.9 m **analysis** width labelled "not your measurement" | Templates intentionally never guess widths (08 §5) | Made |
| D-L2-10 | 2026-11-28 | Renderer = Core Animation (one mask texture + shape layers), rotation-compensated each AR frame | Cheap, no per-pixel views; Metal only if profiling demands it | Made |
| D-L2-11 | 2026-11-28 | Analyze button kept as **Capture for review** (same id `lens.analyze`) | Continuous scanning needs no shutter; saving to a place stays deliberate and reviewed | Made |
| D-L2-12 | 2026-11-28 | Photo mode also runs the on-device model (image-only assessment, never red) | Simulator/Tier C verification and usefulness | Made |
| D-L2-13 | 2026-11-28 | Live usage limits in memory (single process) | Hackathon; DB counter is P1 | Made, temporary |
| D-L2-14 | 2026-11-28 | Keep DETR F16P8 (founder-approved); **DeepLabV3 rejected** as fallback | Mac: 4× faster but missed chairs and has no floor/stairs classes; any other switch only after an iPhone benchmark | Made |
| D-L2-15 | 2026-11-28 | Bundle `THIRD-PARTY-NOTICES.txt` (attribution + full Apache-2.0 text) and an in-app *About live detection* sheet | Apache-2.0 §4; no upstream NOTICE file | Made |
| D-L2-16 | 2026-11-28 | Hysteresis: a new displayed state needs 2 agreeing inference frames; profile changes are immediate | Removes red/amber flicker while moving | Made |
| D-L2-17 | 2026-11-28 | Floor contact kept as smoothed **world** points, re-projected to the current camera each frame | Distances stay right while turning/walking; raycast noise damped; a moved object is followed | Made |
| D-L2-18 | 2026-11-28 | Merge same-label fragments ≤ 2 % apart; draw "position unclear" only in the lower-central area; doors/people must be nearer in image-only mode | From the labelled evaluation (05 §2); tuned on the same set — re-check on held-out frames | Made, provisional |
| D-L2-19 | 2026-11-28 | Adaptive pacing from measured camera FPS, thermal state and model time (never faster than the model) | Camera stays smooth independently of inference | Made |
| D-L2-20 | 2026-11-28 | On-device metrics recorder writes numbers only, only when *Show measurements* is on or `-ALLiveMetrics YES` | Device validation without fabricated numbers; privacy (no images/location) | Made |
