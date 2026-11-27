# 04 — Spatial data model and API (AccessGraph, AccessPath, AccessCommunity)

Contract source of truth: [`packages/contracts/src/indoor.ts`](../../accesslens-backend/packages/contracts/src/indoor.ts) (additive to contract v0). DDL: [`drizzle/0008_indoor_platform.sql`](../../accesslens-backend/drizzle/0008_indoor_platform.sql). Service: [`src/indoor/`](../../accesslens-backend/src/indoor/). Engine: [`packages/engine/src/route.ts`](../../accesslens-backend/packages/engine/src/route.ts).

## 1. Entities (shared, not parallel datasets)

| Concept | Stored in | Notes |
|---|---|---|
| Place, building | `places` | One place = one venue; buildings are not yet separate (future: `place_buildings`) |
| Floor | `place_floors` (`level_index`, label) | 0 = main entrance level, negative = below |
| Navigation node / checkpoint | `checkpoints` | Typed; optional WGS84 point only for outdoor/entrance points |
| Navigation edge | `checkpoint_connections` + **0008** `length_m`, `length_method` | `mode`, directionality. A connection says two checkpoints are linked and how — never that it is usable |
| Edge / node evidence | `observations` (+ `measurements`, `verifications`) | Node evidence: `checkpoint_id`. **Edge evidence: `connection_id`** (column existed, unused until now) |
| Published graph version | **0008** `place_graph_versions` | Immutable JSON snapshot of nodes + edges; `version` = max+1 per place; `restored_from` for rollback |
| Media / panorama | `media_assets` (`panorama_equirect`), `tour_nodes.projection` | Capture orientation: `initial_yaw_deg`, `north_offset_deg` |
| Hotspot | `hotspots` (image x/y or spherical yaw/pitch) | Distinct from navigation links (`tour_links`) |
| Temporary barrier report | **0008** `barrier_reports` | Exactly one target (checkpoint XOR connection), state, recheck time, corroborations, `is_test` |

## 2. Coordinate frames — kept explicit and separate

| Frame | Where it exists today | Rule |
|---|---|---|
| WGS84 (outdoor) | `places.location`, optional `checkpoints.location` | Only from GPS/map pin with accuracy; never used for indoor placement |
| Venue-local metric | **Does not exist yet** | No trustworthy floor plan or survey. Graph versions are therefore `geometry: "schematic"` |
| Floor-local | Only `level_index` | Floors order checkpoints vertically; no x/y |
| AR session | `spatial_anchors.frame_kind = ar_session` (Lens) | Session-local; never assumed to share an origin with another session |
| Panorama / image | `TourAnchor` image (x,y ∈ 0…1) or spherical (yaw, pitch) | Per node; never converted to venue coordinates |

No transform between frames is stored, because none has been measured. Clients must not draw the schematic graph to scale, place nodes on the outdoor map, or project AI boxes into 3D.

## 3. Graph publication (draft → published)

- **Draft** = the live `checkpoints`/`checkpoint_connections` rows plus private (draft) connection evidence.
- `POST /v1/places/{placeId}/graph/publish` (contributor): in one transaction — `SELECT … FOR UPDATE` on the place, snapshot active checkpoints (with floor level/label) and connections whose two ends are active, insert version `max+1`, and publish the place's pending contributor-confirmed connection evidence for the snapshot's connections. `{ restoreVersion: n }` republishes an earlier snapshot as a new version (rollback; evidence is not touched).
- Published versions are never updated. Routes always use the newest version and echo `graphVersion` + `graphVersionId`, so clients can detect a version change and re-plan (version-aware invalidation — there is no route cache to invalidate server-side).
- Coverage returned with the graph: checkpoints, connections, isolated checkpoints, unknown-mode connections, connections with evidence, floors.

## 4. Endpoints (all bearer; additive)

| Operation | Method & path | Who | Notes |
|---|---|---|---|
| `getPlaceGraph` | GET `/v1/places/{placeId}/graph` | any | 404 when nothing is published |
| `listGraphVersions` | GET `/v1/places/{placeId}/graph/versions` | any | newest first, ≤ 100 |
| `publishGraph` | POST `/v1/places/{placeId}/graph/publish` | contributor | 201; 409 if no active checkpoints |
| `planRoute` | POST `/v1/places/{placeId}/routes` | any | stateless; profile not stored/logged; 400 for checkpoints outside the published graph |
| `listConnectionEvidence` | GET `/v1/places/{placeId}/connections/{connectionId}/evidence` | any (drafts: contributors) | |
| `addConnectionEvidence` | POST same path | contributor | manual, contributor-confirmed, **private until next publish**; optional measurement validated per feature/unit |
| `listPlaceReports` | GET `/v1/places/{placeId}/reports[?includeClosed=true]` | any | `revision` for polling; notes only for contributors and the reporter |
| `createPlaceReport` | POST `/v1/places/{placeId}/reports` | any signed-in user (incl. guests) | duplicate open report of same category+target → corroborated, `duplicate: true` |
| `reviewReport` | POST `/v1/reports/{reportId}/review` | contributor | confirm / resolve / reject; 409 `stale_state` when already closed |
| `createConnection` (existing) | gains optional `lengthM` + `lengthMethod` (both or neither) | contributor | `paced_estimate` is labelled as an estimate |

Errors follow RFC 9457 problem details as everywhere else. Throttling uses the global per-user limiter (07 §3.3 of the original contracts). Idempotency: publishing twice creates two versions (intended — each is an explicit act); reports are de-duplicated by target+category while open.

## 5. Report lifecycle

`reported` (unconfirmed alert) → `confirmed` (contributor) → `resolved` / `rejected`. Open reports carry `recheck_after` (category default: 12 h for blocked paths and obstructions, 24 h for elevators/doors/entrances/surfaces, 14 days for construction). Past that time the API shows **`stale`** — it is never treated as resolved. A corroborating report pushes `recheck_after` forward. Confirmation resets it from the confirmation time.

## 6. Migration 0008 safety

Additive only: two nullable columns with CHECKs, two new tables, three indexes. Applied to `accesslens_test_indoor` (integration tests) and to the shared dev DB on 2026-11-28 02:37 (no existing row changed). Rollback = drop the two tables and two columns; no other table depends on them except `barrier_reports → checkpoint_connections/checkpoints ON DELETE CASCADE`.

## 7. One behaviour change to existing code

`PlaceFactsRepository` now excludes observations with `connection_id IS NOT NULL` from place-level facts: evidence about a corridor link belongs to routing, and would otherwise be counted as a place-level fact (bucket `__place__`) by the suitability engine. No such rows existed before this work, so existing results are unchanged (backend suite 259/259).
