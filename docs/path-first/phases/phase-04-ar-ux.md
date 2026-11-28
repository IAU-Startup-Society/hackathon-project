# Phase 04 — Ground-aligned AR path experience (P0)

**Status:** implemented · phone pending · **Updated:** 2026-11-28

## Purpose
Draw the passage on the floor in the right place, degrade honestly, and keep the screen calm.

## Prerequisites
Phase 03 passage in world space.

## Affected files
`LensFeature/LiveOverlayView.swift`, `SpatialKit/Path/GroundOverlayProjection.swift`, `LensFeature/LiveLensController.swift` (alerts).

## Tasks
- World-anchored dashed line + stop bar by reason ✅
- Near-plane clipping ✅
- Hidden when tracking is not normal ✅
- ≤ 1 object, footprint line + short name ✅
- Rate-limited haptic/spoken notice on candidate ↔ blocked ✅
- EN/TR parity for all new strings ✅
- Physical alignment and FPS ⏳

## Tests / evidence
Projection and clipping unit tests; app builds; Lens UI tests.

## Exit criteria
Path appears on supported surfaces, reacts to obstructions, degrades on tracking loss — **phone pending**.

## Rollback / fallback
Developer view toggle; revert overlay file.

## Limitations
Tab bar still visible (L12).
