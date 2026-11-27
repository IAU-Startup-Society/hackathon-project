# 03 — Roadmap and acceptance targets

> Targets are **engineering targets, not measurements** until 05 says otherwise. Device: iPhone 13 (A15, no LiDAR).

## 1. Smallest working hackathon slice (P0)

Open Lens → local scanning starts by itself → a real chair in the path gets a red/amber silhouette with a short reason → it stays on the chair while panning → moving/removing it updates/clears within ~1 s → profile switch changes the assessment → offline keeps local scanning → "Capture for review" saves through the existing flow.

| P0 item | Status (2026-11-28) |
|---|---|
| Audit + fix missed chair (prompt/schema) | ✅ code + 6-frame evidence |
| Automatic scanning lifecycle, pause/resume, stop on leave/background | ✅ code; unit-tested on Simulator; device pending |
| Verified local segmentation model | ✅ DETR F16P8, hash-verified, bundled via script |
| Real silhouette masks + outlines | ✅ Simulator photo mode (real frames); AR overlay device pending |
| Tracking + alignment | ✅ code + tests (rotation compensation); device pending |
| Basic corridor relevance + profile | ✅ code + tests |
| Graceful cloud failure / offline | ✅ code + tests (scheduler, statuses) |
| Working real-device demo | ⏳ needs the iPhone |

## 2. Quantitative thresholds for the device run (to confirm or relax after measuring)

| Measure | Target | Fail if |
|---|---|---|
| Local inference rate | ≥ 5 updates/s sustained (aim 10–12) | < 3 /s |
| Mask alignment while panning ~30°/s | ≤ 30 px at 1 m | > 60 px |
| Stale mask after removal | gone ≤ 1 s | visible > 2 s |
| Camera preview | device frame rate, no stutter during cloud calls | visible freeze |
| Cloud | ≤ 1 in flight; ≥ 3 s apart; no storm on errors | > 1 in flight or < 3 s |
| Thermal | no `critical` within 10 min at room temperature | `critical` < 10 min |

## 3. Next (P1)

1. Device run and measurements (05 §4); tune `minInferenceInterval`, confirm F16P8 vs F16.
2. Annotate 20–30 consented frames (chair centre/edge, bag, box, cart, stairs, ramp, threshold) with reference masks → mask IoU and corridor-classification recall/precision.
3. DB-backed live usage counter (replace in-memory limits); record per-session cloud calls/cost.
4. Spoken/haptic alert tuning with users; Turkish voice check.
5. Optional: Depth Anything V2 Small for Tier B relative depth → unknown low obstacles.

## 4. Later (P2)

LiDAR depth association + mesh highlighting (phase 06), YOLO/other instance model after licence decision, custom accessibility classes (cables, thresholds, curbs), persistent/shared anchors, tour hotspot reuse.
