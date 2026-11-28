# Phase 02 — Ramps, positive features and semantic fusion (P0)

**Status:** implemented · ramp recall unvalidated · **Updated:** 2026-11-28

## Purpose
Make ramps and step-free transitions first-class in the cloud semantics and present positive features honestly.

## Prerequisites
Live cloud endpoint (Live 2.0).

## Affected files
`accesslens-backend/src/analysis/prompts/live-2026.11-2.ts` (new), `src/live/live.service.ts`, `packages/contracts/src/live.ts` (constant), `test/unit/live.test.ts`, `src/scripts/live-v2-compare.ts`; iOS `PathHUD.swift` (`PositiveFeature`).

## Tasks
- Prompt audit ✅
- Prompt v2 with ramp/stairs/curb/flat-floor disambiguation, ordering, stricter walkway relation ✅
- Same schema, v1 safety rules verbatim (unit-tested) ✅
- Positive features: ramp/elevator/handrail, side only while camera aligned (< 15°) ✅
- v1 vs v2 on 6 people-free frames ✅
- Real ramp frames ❌ blocker

## Tests / evidence
Backend unit 97 + live tests 27 pass; Gemini comparison 12 calls ($0.0174).

## Exit criteria
Ramp examples categorised when detected — **not testable without ramp frames**; no fabricated slope/width/world position ✅; cloud never overrides deterministic constraints ✅.

## Rollback / fallback
Switch `live.service.ts` back to `LIVE_2026_11_1` and the constant.

## Limitations
v2 missed a cable once (n=1); elevator still called door.
