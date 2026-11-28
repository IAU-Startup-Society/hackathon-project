# Phase 05 — AccessPath pilot (mapped indoor routing)

**Status:** owned by the indoor-platform session · **Updated:** 2026-11-28

## Purpose
Profile-constrained routing over a verified indoor graph with an honest no-verified-route result.

## Prerequisites
—

## Affected files
Not in this work. See `docs/indoor-platform/`, `accesslens-backend/packages/engine/src/route.ts`, `contracts/indoor.ts`, `src/indoor/`, iOS `RouteFeature`.

## Tasks
- Agreed ownership and wording with the indoor-platform session (PF-09) ✅
- No second router built ✅
- Lens → route launch hook: not built (optional later)

## Tests / evidence
—

## Exit criteria
Tracked in docs/indoor-platform.

## Rollback / fallback
—

## Limitations
Real T Blok data has only stairs connections (honest no-route for wheelchairs).
