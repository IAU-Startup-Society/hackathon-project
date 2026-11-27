# Phase 03 — AccessPath and journey preview (P0)

**State:** Engine + API DONE; iOS see STATUS

| | |
|---|---|
| Dependencies | Phase 01 |
| Implementation files | `packages/engine/src/route.ts`, `test/route.test.ts`, `src/indoor/indoor.service.ts`, `RouteFeature/*` |
| Migrations | none |
| Test command | `cd accesslens-backend/packages/engine && npx vitest run` |

## Tasks

- P0: deterministic Dijkstra with profile constraints; verified vs with-unknowns vs alternative; no-route explanation; route steps with tour stops; route UI and journey preview.
- P1: lengths and turn hints only when geometry exists.
- P2: A* once venue coordinates exist (admissible heuristic needs real distances).

## Acceptance criteria and evidence

- Tests prove a step-free profile avoids stairs ✅; narrower passages handled by importance ✅; unknown conditions cannot be silently approved ✅ (engine 26/26, integration 9/9).

## Observed results

Engine 56/56 (26 routing) 2026-11-28 02:26. Real T Blok: entrance → classroom 19 = `not_connected`; stairs segments = `no_compatible_route` for manual wheelchair, `verified_route` for a profile with no needs; 10–50 ms on the Mac.

## Risks

Sparse real graph produces mostly 'not connected' — truthful; needs survey.

## Fallback

Chain view remains.
