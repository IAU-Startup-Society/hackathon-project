# 09 — Test and performance report

Verification levels: **A** automated test · **L** live API run on the Mac (dev DB) · **S** iOS Simulator · **D** physical iPhone 13 · **M** manual review · **H** hypothesis / not measured.

## 1. Automated tests (A)

| Suite | Command | Result (2026-11-28) |
|---|---|---|
| Engine (incl. 26 new routing tests) | `cd accesslens-backend/packages/engine && npx vitest run` | **56/56** passed (4 files) |
| Contracts (OpenAPI no-nullable-components, route table) | `pnpm --filter @accesslens/contracts test` + `check:openapi` | **13/13**; `openapi.json is up to date` |
| Backend full (unit, e2e, integration incl. new `indoor.test.ts` 9 tests) | `TEST_DATABASE_URL=…/accesslens_test_indoor pnpm test` | **259/259** passed (26 files), typecheck clean |
| iOS TourFeature (360° viewer) | see §4 | see §4 |
| iOS RouteFeature + APIClient | see §4 | see §4 |

Integration coverage (`test/integration/indoor.test.ts`): DB CHECK lists = contract registries; engine and contract enums identical; no graph before publication; viewer cannot publish (403); connection evidence private until publish, invisible to viewers; visual estimates stored but unused; measurement/feature validation; immutable snapshot (later checkpoint not in v1); versions 1→2→restore 1 as v3; coverage numbers; step-free → elevator, no needs → stairs; checkpoints outside the graph and wrong catalog versions rejected; cross-client report (unconfirmed → unknown, duplicate corroborated, note hidden from others, viewer cannot review, confirmed → no route, stale → unknown, resolved → verified, closed report not re-reviewable); report target validation; connection evidence excluded from place facts.

## 2. Live API runs on the Mac (L) — port 3350, dev DB, 2026-11-28 ~02:40

| Case | Result | Latency (curl `time_total`, localhost) |
|---|---|---|
| T Blok graph v1 published from existing rows | 8 checkpoints, 2 connections (both stairs), 4 isolated, 0 with evidence, 3 floors | — |
| T Blok entrance → classroom 19, manual wheelchair | `not_connected` | 0.050 s |
| T Blok outdoor stairs → B1 entrance, manual wheelchair | `no_compatible_route`, blocker `STAIRS_NOT_STEP_FREE` | 0.029 s |
| Same, profile with no needs | `verified_route` via `stairs` | 0.039 s |
| FX-01 (Demo fixture) E1 → R101, manual wheelchair 80 cm, before door width | `route_with_unknowns` (E1 door width not measured) | 0.037 s |
| FX-01 after a fixture tape width on E1 | `verified_route` via elevator, 1 floor change | — |
| FX-01, guest files test report "elevator out of service" | wheelchair route → `route_with_unknowns` | — |
| …contributor confirms | `no_compatible_route` (stairs have 18 steps > 0) | — |
| …contributor resolves | `verified_route` again; `reportsRevision` changed at each step | — |

Latency numbers are single localhost requests on an Apple M4 — **not** phone or network latency (H for the device).

## 3. Physical iPhone 13 (D) — NOT RUN

No phone was attached to this session and installing on a phone needs the founder (PARALLEL-WORK §7). To measure in Phase 06: viewer first-image load time, 360° frame rate while panning (Instruments Core Animation FPS), peak memory with an 8K equirect, gesture latency, route request latency over ngrok, report propagation time between two phones (poll interval 30 s), offline behaviour (airplane mode → error states), battery/thermal over a 10-minute navigation session. None of these numbers exist yet.

## 4. iOS results (S)

Filled in from the agent runs — see STATUS §2.
