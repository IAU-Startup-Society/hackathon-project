# 06 — Known limitations and risk register

## 1. What the system does **not** do (say this in the demo)

- It is an information aid, not a mobility or collision-avoidance device. "Nothing flagged" never means the way is clear (shown on screen).
- Masks are **2D, camera-aligned** silhouettes from a semantic model; not a 3D scan, not a mesh, not occluded parts.
- Touching objects of the same class merge into one region (semantic segmentation + connected components).
- Distances come from floor raycasts against ARKit planes: approximate; **clearance and widths are never measured** (always stated).
- The "estimated path" is the camera's horizontal heading with the person's own width (or a 0.9 m analysis width that is labelled as not their measurement). The camera direction is not necessarily the walking direction.
- Overlays are rotation-compensated between inferences; sideways **translation** (parallax) is not compensated.
- Cloud descriptions are coded hints, never published, never stored; they cannot erase a local detection.

## 2. Risk register

| ID | Risk | Likelihood / impact | Mitigation / status |
|---|---|---|---|
| R-01 | Nothing verified on a phone yet (overlay alignment, raycasts, FPS) | certain / high | Device checklist in 05 §4; first task when the iPhone is connected |
| R-02 | DETR F16P8 slow on A15 (Apple shows 1224 ms on an older iPad) | medium / high | Measure with the in-app benchmark; adaptive pacing keeps the camera smooth; DeepLabV3 rejected (D-L2-14); F16 (85 MB) only if an iPhone benchmark shows it helps |
| R-03 | Mislabels (coat→bed, wall→train, elevator→refrigerator) | high / medium | Background labels never warned; unknown labels need floor contact; red needs known class or cloud corroboration + metric geometry + 2 hits |
| R-04 | False reassurance from missed objects | medium / high | No green "clear path"; explicit "does not mean the way is clear"; positive only from cloud evidence |
| R-05 | Privacy: live frames with people | medium / high | Live cloud is a **separate opt-in**; frames ≤768 px, not stored, not logged; prompt forbids describing people; on-device path sends nothing |
| R-06 | Cost runaway | low / medium | ≤1 in flight, ≥3 s gating, per-user minute/day limits, shared daily budget; backoff |
| R-07 | YOLO licence (AGPL) | — | Not shipped; decision D-L2-03 |
| R-08 | DETR licence | low / medium | Verified 2026-11-28 (01 §6): Apache-2.0, no upstream NOTICE; licence + attribution bundled and shown in-app (D-L2-15) |
| R-09 | In-memory live limits: per-user minute/day counters and today's live spend live in the Node process — they reset on every restart, are not shared between processes or instances, and a restart mid-day lets live spend start from 0 again (keyframe spend is still read from the database) | certain / low for the hackathon (one process) | DB-backed counter (table + one row per call, no image) before any multi-instance or public use |
| R-10 | Thermal / battery during long scans | medium / medium | Inference slowed at `serious`, stopped at `critical` with status "Paused: phone is hot" |
| R-11 | Raycast hits a table top instead of the floor | medium / medium | Hits must be ≥ 0.5 m below the camera; else image-only |
| R-12 | Model asset missing in a build | medium / low | Synchronized folder → build still succeeds; Lens says "Live detection not installed"; cloud-only mode is labelled LIMITED |
| R-13 | Elevator not named by Gemini live prompt in 1/1 elevator frame | medium / low | Observe in device runs; prompt v2 if repeated |
| R-14 | ~~`FindingsTray` empty state said "tap Analyze"~~ | — | Fixed 2026-11-28 (EN/TR) |
| R-15 | Evaluation rules (fragment merge, door/person nearness, clutter filter) tuned on the same 11 frames they were measured on | certain / medium | Collect a held-out set of consented frames on the phone; re-run `run-eval.sh` on it |
| R-16 | Model cannot outline cables, thresholds, curbs, ramps, handrails | certain / high for those users | Cloud hints (listed, not drawn); *About live detection* says so; future custom model is P2 |
| R-17 | Hysteresis adds one inference interval (~80–170 ms target) before a state change is shown | certain / low | Profile changes bypass it; tracks are hidden immediately when missed (fade outline only) |
| R-18 | Battery reading is coarse (iOS reports 5 % steps) | certain / low | Use ≥ 10 min runs; read thermal and model-time trends instead |
