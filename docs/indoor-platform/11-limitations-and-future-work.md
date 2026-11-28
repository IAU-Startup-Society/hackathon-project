# 11 — Limitations and future work

## Not done, and why

| Item | Why | What unblocks it |
|---|---|---|
| Verified step-free route for T Blok | Only 2 connections recorded (both stairs); elevator −1 → −2 reach, walkway links, door widths not surveyed | Founder survey at T Blok: record connections (Capture "From here you can reach…" or API), add tape-measured widths, publish graph v2 |
| World-anchored AR route ribbon | No venue-local coordinate frame; no surveyed marker poses | Measured floor plan or marker survey; then ARKit image tracking with true marker size (06 §5 L3) |
| QR checkpoint identification | P1, not built in this iteration | Print codes at authorised checkpoints; VisionKit scanner |
| Real 360° panoramas | No 360° camera; iPhone Pano is not spherical; on-device stitching not validated | A 360° camera export (2:1, GPano XMP checked) or a validated stitching pipeline (07) |
| Report photos | Would capture people; redaction not validated for this flow | Redaction review step before publication |
| Device performance | Nothing measured on iPhone 13 for viewer/route UI | Phase 06 device run (09 §3 checklist) |
| Push / deploy | Founder approval required | Founder |
| In-app graph publication and connection measurements | Publishing a map version and adding evidence on a connection are API/CLI only (`pnpm graph:publish`, `POST …/connections/{id}/evidence`); captured connections reach routing only after a CLI publish | "Publish map version" + "Add measurement" steps in AccessCapture |
| Edge length editing | Lengths can only be set when a connection is created | PATCH endpoint (small) |
| Multi-building venues | One place = one building | `place_buildings` |
| Wheelchair-user evaluation | None done; prototype is not a validated mobility or safety aid | Participatory sessions with consent; no unsupervised trials |

## Known risks

- **Sparse graphs read as "not connected".** Clear wording and coverage counts mitigate; the fix is surveying, not code.
- **Template defaults.** Width is unchecked until the user enters their aid width — the response's `constraints[]` makes this visible.
- **Elevator status.** Almost never "recently confirmed"; shown as a caveat, not a blocker, so verified routes through elevators carry a visible note.
- **Report spam.** Global per-user rate limit only; duplicates are merged; moderation tools are future work.

## Future (Phase 07, research only)

Robust stitching (OpenCV ≥ 4.5 Apache-2.0, backend), ARWorldMap relocalization, offline venue packs, seated-height capture with recorded height, multi-floor survey tooling, optional LiDAR/RoomPlan (LiDAR devices only), photogrammetry and Gaussian splatting (gsplat Apache-2.0 / MetalSplatter MIT — **not** the INRIA non-commercial code), "Ask the Place" grounded only in verified data, institutional dashboards.
