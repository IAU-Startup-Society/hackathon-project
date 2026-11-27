# Phase 01 — Detection fix and automatic scanning

**Priority:** P0 · **Status:** code DONE, simulator/unit verified; device run pending · **Updated:** 2026-11-28

**Objective.** Report chairs and any object that may restrict movement; scan continuously without pressing a button; honest statuses.

**Evidence before.** 00 §3: old prompt returned 0 chairs on 2 real chair frames; Analyze was the only trigger.

**Tasks / done.**
- [x] Prompt `live-2026.11-1` (any obstacle, unknown objects, visible ≠ barrier, codes only) — `src/analysis/prompts/live-2026.11-1.ts`
- [x] Contract `live.ts`, route `POST /v1/live/frames` (stateless), per-item validation (`live-mapping.ts`), fixture provider, limits, budget, deadline 9 s
- [x] Fixtures/tests: chair centre, chair side, box, bag, staircase, ramp survive mapping (`test/unit/live.test.ts`); HTTP test (`test/integration/live-api.test.ts`)
- [x] iOS automatic lifecycle: start after onboarding in AR mode; pause/resume; stop on leaving Lens, background, mode change; results from old sessions/epochs dropped (`LiveLensController`, `LiveVisionPipeline`, `LensScreen.syncLive`)
- [x] Cloud scheduling: ≤ 1 in flight, ≥ 3 s, scene-change gating, 9 s refresh, backoff 5→60 s, `Retry-After` (`CloudScheduler`)
- [x] Statuses: Starting, LIVE, LIVE · on-device only, LIVE · cloud limited, LIMITED · cloud only, PAUSED, LIVE · tracking limited, unavailable (no AR / not installed / failed / hot)
- [x] Separate live-cloud opt-in; consent/safety/camera texts corrected (EN/TR)
- [ ] Device run (05 §4)

**API/data changes.** Additive contract (04); config `LIVE_ANALYSES_PER_MINUTE`, `LIVE_ANALYSES_PER_DAY`. No migration.

**Acceptance.** Scanning starts without a tap ✅(code); chair frames return chairs ✅(6-frame evidence); service failure never shows as an empty successful scan ✅(status + "does not mean the way is clear"); one cloud request in flight ✅(tests).

**Fallback.** Without cloud: on-device only (labelled). Without model: cloud-only approximate boxes (labelled LIMITED).

**Risks.** R-05 privacy, R-06 cost, R-09 in-memory limits.
