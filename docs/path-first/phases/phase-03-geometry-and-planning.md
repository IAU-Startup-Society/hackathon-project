# Phase 03 — Geometry and local passage planner (P0 core; P1 depth)

**Status:** implemented · depth deferred · **Updated:** 2026-11-28

## Purpose
Profile-aware occupancy/clearance on supported ground with explicit unknown state and safe no-path results.

## Prerequisites
Phase 01 ground evidence; ARKit horizontal planes (classification on A12+).

## Affected files
`SpatialKit/Path/{GroundGrid,PassagePlanner,PassageRelevance,GroundOverlayProjection}.swift`.

## Tasks
- Floor plane selection (classified floor → horizontal → estimated) ✅
- Projection with grazing/range rejection ✅
- Session grid with TTL→unknown and clear hysteresis ✅
- Inflated planner, no corner cutting, LOS smoothing ✅
- Typed no-path results ✅
- Profile switch re-plans ✅
- Depth Anything V2 Small benchmark ⏸ deferred (PF-02)

## Tests / evidence
Deterministic tests: open corridor, blocked, side obstacle, narrow gap, profile widths, unknown band, stairs, no start, start-beyond-chair, bend, grid hysteresis, projection, clipping.

## Exit criteria
No path through occupied or unknown space in tests ✅; insufficient scale → image-only, no metres ✅.

## Rollback / fallback
`setPassage(.imageOnly)` only; or revert.

## Limitations
Disc footprint (L5); single plane (L4).
