# 01 — Audit of the existing system (2026-11-28)

Inspected read-only at commit `fe01af1` on `main` (one shared checkout; 6+ other Claude sessions active; shared device server `node dist/main.js` on :3310 behind ngrok). Method: repository docs (`docs/accesslens/`, `docs/live-2/`), source, migrations, and SQL queries against the dev database `accesslens` on :5433. There is **no** `docs/path-first/` folder at audit time (a parallel Lens session is creating it).

## 1. What already existed

| Area | Existing implementation (evidence) | Reused as |
|---|---|---|
| Stack | NestJS 12 + Fastify 5, Drizzle (hand-written migrations 0000–0007), PostgreSQL 18 + PostGIS 3.7 (Docker, :5433), zod 4 contracts → OpenAPI 3.0.3 → Swift OpenAPI Generator; SwiftUI app, iOS 18 minimum, local package `AccessLensKit` | Unchanged; additive only |
| Places / AccessMap | `places`, `place_floors`, MapKit Explore with personal status pins (`ExploreFeature`), `POST /v1/places/query` | Venue discovery entry point |
| Checkpoints & connections | `checkpoints` (typed: entrance, corridor, elevator, stairs, ramp, room…), `checkpoint_connections` (`mode`: walkway/door/ramp/stairs/elevator/platform_lift/escalator/unknown, bidirectional flag); contributor-only writes; capture "From here you can reach…" step | **Graph nodes and edges** |
| Chain view | `GET /v1/places/{id}/chain` — BFS from the entrance; explicitly "not usability evidence" | Kept; routing is a separate endpoint |
| Evidence | `observations` (review states, publication, verification level, temporal class, `connection_id` column **unused**), `measurements` (quantity/unit/method/uncertainty), `verifications`; engine `ResolvedPlace` (tiers, freshness windows, conflicts, accepted measurement methods) | **Edge/node evidence**; routing reuses the resolver so place results and routes read evidence identically |
| Personal results | `packages/engine` deterministic evaluation, catalog `2026.11-1` (R01–R14), templates (wheelchair, walker, cane, …), profiles on device only (ADR-014) | **Route constraints** from the same profile |
| Tours / AccessView | `tours` → `tour_nodes` (projection flat/equirectangular/cylindrical_partial, initial yaw/pitch, north offset) → `tour_links` + `hotspots` (image or spherical anchors); signed media URLs; uploads accept `panorama_equirect` with a 2:1 check | Viewer + journey preview |
| Media | Presigned local-storage uploads, sharp re-encode (metadata stripped), redaction status column | Unchanged |
| AI | Gemini adapter (`gemini-3.5-flash-lite` configured), prompts versioned, fixture provider; Live 2.0 `POST /v1/live/frames` stateless | Unchanged; routing never calls it |
| Live / Path First | Core ML DETR segmentation, overlays, live cloud fusion (docs/live-2) | Unchanged; owned by another session |

## 2. Real pilot data (dev DB, queried 2026-11-28 02:10)

- **İAÜ Florya Kampüsü — T Blok** (`53a2e98a-…`, not a fixture): 8 active checkpoints (13 incl. archived) over 3 floors (Zemin kat, -1, -2), **2 connections, both `stairs`** (outdoor stairs → B1 entrance; inner stairs -1 → -2 corridor). No walkway, door or elevator connections recorded. No observation attached to any connection.
- Published photo walkthrough **tour v3** `01a21e85-…`: 10 real **flat** photos (1536×2048 / 2048×1195…), 18 links, 8 observation hotspots on published T Blok observations. No 360° imagery exists (founder: no 360° camera).
- 8 published, contributor-confirmed T Blok observations at checkpoints (entrance, door, elevator, surface, stairs); 13 checkpoints in total, 5 archived. FX-01 has 8 published fixture observations.
- FX-01 "Demo fixture · Fixture Hall" (fixture, labelled) with 6 checkpoints.

**Consequence:** the existing data cannot yet support a verified step-free route from the T Blok entrance to classroom 19 — not because the engine is strict, but because nobody has recorded whether (and how) the floor -1 elevator reaches floor -2, or the walkway links. The truthful routing answer today is "not connected in the mapped data" / "no compatible route (stairs)". This is a human survey task (founder at T Blok), not a software task.

## 3. Gaps against the master prompt (before this work)

| Gap | Severity | Resolved in |
|---|---|---|
| No routing engine at all | P0 | Phase 03 — `packages/engine/src/route.ts` |
| Connections carry no constraints, evidence or length | P0 | Phase 01 — connection evidence endpoint, migration 0008 lengths |
| No graph publication / versioning / rollback | P0 | Phase 01 — `place_graph_versions` |
| No temporary barrier reports | P1 | Phase 05 — `barrier_reports` |
| Viewer shows a text fallback for equirectangular nodes | P0 | Phase 02 — native 360° viewer (TourFeature) |
| No indoor navigation flow (manual start, steps, loss handling) | P0 (manual) | Phase 04 — RouteFeature navigation |
| No AR route guidance with a valid venue transform | P1 | **Not built** — no venue coordinate frame exists (see 06 §5) |
| Panorama stitching on iPhone 13 | P1 | Not built; import of genuine equirect + directional photos instead (05 §2) |

## 4. Constraints carried forward

- One checkout, commit by pathspec, migrations under `drizzle/.lock`, contracts additive only, per-session ports/DBs/simulators (`docs/accesslens/PARALLEL-WORK.md`). This work used port **3350**, test DB **`accesslens_test_indoor`**, simulators "iPhone 17e" (viewer) and a new "AL Indoor" (route UI).
- The shared :3310 server runs an older build; it does not serve the new endpoints until the founder restarts it (PARALLEL-WORK §7).
- Push only with founder approval; nothing was pushed by this work.
