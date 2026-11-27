# Phase 04 — Traversability and personalisation

**Priority:** P0 (basic) / P1 · **Status:** code DONE + unit tests; device geometry pending · **Updated:** 2026-11-28

**Objective.** Decide whether an object restricts *this person's* likely movement, not just whether it exists.

**Rules (deterministic, `Traversability.swift`).**
| Input | Result |
|---|---|
| Footprint raycast to a plane, inside corridor (½ width), 0–4.5 m, known class, ≥ 2 hits, tracking normal | **observedObstruction** |
| Same but image-only geometry, unknown class without cloud, not yet confirmed, tracking limited, person, door | **potentialBarrier** |
| Within corridor + 0.25 m margin | potentialBarrier (`atPathEdge`) |
| Outside / behind / > 4.5 m | outsideEstimatedPath (stairs > 4.5 m stay potential for step-free needs) |
| Stairs in corridor | observed if step-free required (confirmed), else potential (`levelChange`) |
| Cloud `positive_access_feature` | positiveFeature (never "safe route") |
| No floor contact and no geometry | **unknown** (not "fine") |
Always added: `clearanceNotMeasured`, `directionFromCameraOnly`. Cloud path relation refines only image-only/unknown cases.

**Needs (AccessDNA → `MobilityNeeds`).** step-free = `maxSteps == 0` (or R01 critical with no number); width = person's `aidClearWidthCm` else 0.9 m analysis width labelled "not your measurement"; handrail (R02), stable ground (R12), rest (R11). Presets are conveniences; "Assess for…" switches templates live without editing the stored profile.

**Tests (all pass).** Same chair centre/edge/aside; width change flips the same chair; stairs wheelchair vs cane; no metric geometry → potential; limited tracking → never observed; unknown object until corroborated; not-on-floor → unknown; cloud relation only refines without metric; unconfirmed → potential; positive only from evidence; AccessDNA mapping; heading frame.

**Not done.** Metric clearance, slope, threshold height (needs LiDAR/measurement); intended-direction input; temporal "chair removed" message beyond track expiry.
