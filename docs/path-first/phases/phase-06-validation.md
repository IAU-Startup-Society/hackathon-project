# Phase 06 — Validation, stabilisation, demo (P0)

**Status:** partly done · phone blocked · **Updated:** 2026-11-28

## Purpose
Run every affected suite, fix regressions, benchmark the phone, prepare an honest demo.

## Prerequisites
Phases 01–04.

## Affected files
`docs/path-first/08-test-and-performance-report.md`, `09-demo-and-runbook.md`.

## Tasks
- SpatialKit 128 + LensFeature 41 tests ✅
- Backend unit 97, live 27, typecheck ✅
- App build ✅
- Lens UI tests (see 08)
- Device checklist D1–D10 ⏳ (iPhone unavailable)
- Performance on A15 ⏳

## Tests / evidence
See 08.

## Exit criteria
Buildable vertical slice ✅; device status explicit ✅; no production-ready claims ✅.

## Rollback / fallback
—

## Limitations
Full package test run is blocked by other sessions' in-progress targets at times; my targets were tested in isolation.
