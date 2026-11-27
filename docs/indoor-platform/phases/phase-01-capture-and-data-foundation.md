# Phase 01 — Capture and data foundation (P0)

**State:** DONE — code and automated tests; real T Blok graph v1 published as a faithful snapshot

| | |
|---|---|
| Dependencies | Phase 00 |
| Implementation files | `packages/contracts/src/indoor.ts`, `src/indoor/*`, `src/checkpoints/checkpoints.{repository,service}.ts`, `src/places/place-facts.repository.ts` |
| Migrations | `drizzle/0008_indoor_platform.sql` |
| Test command | cd accesslens-backend && TEST_DATABASE_URL=postgres://accesslens:…@127.0.0.1:5433/accesslens_test_indoor pnpm test |

## Tasks

- P0: versioned graph snapshots + restore; connection evidence (drafts published with the graph); optional connection length + method; permissions.
- P1: PATCH connection length; in-app connection-evidence form (currently API only).
- P2: buildings table; venue-local frame.

## Acceptance criteria and evidence

- A real venue draft with linked viewpoints can be persisted, reviewed and published without losing provenance — ✅ API + integration test; T Blok graph v1 (8 checkpoints, 2 connections) published 2026-11-28 from existing rows, no new geometry.
- No fake geometry — ✅ `geometry: "schematic"`, no coordinates.

## Observed results

Integration `test/integration/indoor.test.ts` 9/9; backend suite 259/259 (26 files) on 2026-11-28 02:34.

## Risks

Concurrent publishes serialise on the place row lock; unique (place, version) guards the rest.

## Fallback

If publication fails, routes keep using the previous version.
