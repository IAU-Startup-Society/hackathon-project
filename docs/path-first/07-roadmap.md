# 07 — Roadmap

Critical path (hackathon): **phone run of the path-first Lens** → fix what the phone shows → ramp frames → demo. Everything else is secondary.

| Phase | Goal | Status (2026-11-28) | Spec |
|---|---|---|---|
| 00 | Audit, research, replay harness, baseline | done | [phase-00](phases/phase-00-audit.md) |
| 01 | Path-first perception + HUD | implemented, unit/replay tested; **phone pending** | [phase-01](phases/phase-01-path-first.md) |
| 02 | Ramps, positive features, semantic fusion | prompt v2 + UI done; **ramp recall unvalidated (no ramp frames)** | [phase-02](phases/phase-02-ramp-and-semantics.md) |
| 03 | Geometry and local passage planner | implemented, tested; depth deferred (PF-02) | [phase-03](phases/phase-03-geometry-and-planning.md) |
| 04 | Ground-aligned AR path experience | one-line indicator implemented; **phone pending** | [phase-04](phases/phase-04-ar-ux.md) |
| 05 | AccessPath pilot (mapped routing) | **owned by indoor-platform session** (PF-09) | [phase-05](phases/phase-05-indoor-pilot.md) |
| 06 | Validation, stabilisation, demo | simulator/unit/backend done; phone blocked | [phase-06](phases/phase-06-validation.md) |
| 07 | Post-hackathon | documented | [phase-07](phases/phase-07-post-hackathon.md) |

## Next three priorities

1. **Run on the iPhone 13** (09 §3): passage line alignment on the floor, stability while turning/walking, chair-in-aisle invalidation, glass door, stairs; record metrics (camera FPS, model ms, end-to-end) with the recorder. Fix the first real-world failure before anything new.
2. **Collect consented ramp scenes** (ramp beside stairs, isolated ramp, blocked ramp, flat corridor with floor lines, threshold) and run `live-v2-compare.ts` on them; adjust the prompt only with that evidence.
3. **Move ground-grid building off the main actor** if the phone shows camera-FPS drops during inference; otherwise tune grid TTLs/start window from the device recording.
