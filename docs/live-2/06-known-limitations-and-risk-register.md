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
| R-02 | DETR F16P8 slow on A15 (Apple shows 1224 ms on an older iPad) | medium / high | Measure; fall back to F16 (85 MB) or DeepLabV3 adapter; scheduler already adapts (latest frame wins) |
| R-03 | Mislabels (coat→bed, wall→train, elevator→refrigerator) | high / medium | Background labels never warned; unknown labels need floor contact; red needs known class or cloud corroboration + metric geometry + 2 hits |
| R-04 | False reassurance from missed objects | medium / high | No green "clear path"; explicit "does not mean the way is clear"; positive only from cloud evidence |
| R-05 | Privacy: live frames with people | medium / high | Live cloud is a **separate opt-in**; frames ≤768 px, not stored, not logged; prompt forbids describing people; on-device path sends nothing |
| R-06 | Cost runaway | low / medium | ≤1 in flight, ≥3 s gating, per-user minute/day limits, shared daily budget; backoff |
| R-07 | YOLO licence (AGPL) | — | Not shipped; decision D-L2-03 |
| R-08 | DETR licence | low / medium | Apache-2.0 upstream; keep NOTICE; founder confirms (D-L2-02) |
| R-09 | In-memory live limits reset on restart | certain / low | Hackathon scope; DB-backed counter is P1 |
| R-10 | Thermal / battery during long scans | medium / medium | Inference slowed at `serious`, stopped at `critical` with status "Paused: phone is hot" |
| R-11 | Raycast hits a table top instead of the floor | medium / medium | Hits must be ≥ 0.5 m below the camera; else image-only |
| R-12 | Model asset missing in a build | medium / low | Synchronized folder → build still succeeds; Lens says "Live detection not installed"; cloud-only mode is labelled LIMITED |
| R-13 | Elevator not named by Gemini live prompt in 1/1 elevator frame | medium / low | Observe in device runs; prompt v2 if repeated |
| R-14 | `FindingsTray` empty-state text still says "tap Analyze" | certain / low | File had another session's edits; change after they commit |
