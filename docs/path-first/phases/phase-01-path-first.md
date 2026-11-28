# Phase 01 — Path-first perception and HUD (P0)

**Status:** implemented · unit/replay tested · phone pending · **Updated:** 2026-11-28

## Purpose
Replace object painting with an observed-ground candidate passage and a minimal, navigation-oriented camera HUD.

## Prerequisites
Phase 00.

## Affected files
`SpatialKit/Path/*` (new), `SpatialKit/Live/{LiveVisionPipeline,Traversability,InstanceExtraction}.swift`, `LensFeature/{PathHUD (new),LensScreen,LiveHUD,LiveOverlayView,LiveLensController}.swift`, LensFeature catalog (+70 EN/TR).

## Tasks
- Ground class grid + connected floor ✅
- Image-space passage (non-metric) ✅
- Passage-based relevance replaces the heading band ✅
- Merge rule refined; may-be-group hedge ✅
- One top bar, one card, details sheet; Review (n) ✅
- One general indicator on the floor; masks only in developer view (founder) ✅
- Wheelchair default profile; readable profile label ✅
- Phone verification ⏳

## Tests / evidence
`PathFirstTests.swift`, `PathHUDTests.swift`, updated `LiveVisionTests`/`LiveLensControllerTests`; replay; app build; Lens UI tests.

## Exit criteria
Clear aisle shown as an observed candidate, side furniture quiet, no passage through unsupported regions — **met in unit/replay tests; phone pending**.

## Rollback / fallback
Developer toggle restores masks/outlines; `passageRelation = nil` restores Live 2.0 relevance; revert the commit.

## Limitations
See 10 §1 (L1–L8).
