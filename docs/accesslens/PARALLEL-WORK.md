# Parallel work rules — Phases 02, 03, 04

> **Status:** in force from 2026-11-27 (founder decision: Phases 02–04 run at the same time in three separate Claude Code sessions on this one checkout). **Owner of this file:** the founder; sessions only append to §10.
> Read this before touching code. If a rule blocks you, stop and ask the founder — do not work around it.

## 1. The setup

- **One checkout** (`~/dev/hackathon`), **one branch** (`main`), three sessions writing at the same time. No worktrees, no second clone, no feature branches.
- Another session's uncommitted files are in your working tree. **Never** `git stash`, `git reset`, `git checkout -- <file>`, `git clean`, `git rebase` or `git pull` while other sessions are active, and never edit, format or delete files you do not own (§2) beyond the tiny shared edits in §3.
- Commit often, **by pathspec**: `git commit -m "…" -- <your paths>`. Never `git add -A` / `git add .` / `git commit -a`.
- **Push:** `git fetch origin`; if `origin/main` is not ahead of `main`, `git push origin main` (never `--force`, never `--no-verify`). If `origin/main` is ahead (a teammate pushed from another machine), **stop and ask the founder** — do not pull or rebase yourself.
- Commit messages end with the co-author line used in this repository.

## 2. Ownership

| Area | Phase 02 (Lens + AI) | Phase 03 (Map + AccessDNA) | Phase 04 (Tours + Capture) |
|---|---|---|---|
| Backend modules (`accesslens-backend/src/`) | `scans/`, `analysis/` (incl. `prompts/`), `observations/` (new), `media/` (new — creates the sharp re-encode + storage pipeline), `places/places-write.*` (create place, [ADR-021](17-decisions-and-open-questions.md#adr-021--places-are-created-at-capture-time-not-entered-by-hand)) as separate files | `places/` (from Phase 01 — now owned by 03), `catalog/`, `suitability/`, `reviews/` | `tours/` (new), `checkpoints/` (new: create checkpoint, connections), `media/uploads*` files inside `media/` **after** Phase 02 has committed `media/` |
| Tables (migrations) | `scans`, `media_assets`, `scan_frames`, `ai_analyses`, `observations`, `spatial_anchors` | `measurements`, `verifications`, `reviews` | `checkpoint_connections`, `tours`, `tour_nodes`, `tour_links`, `hotspots` |
| Drizzle table definitions | `src/db/schema-lens.ts` (new) | `src/db/schema-facts.ts` (new) | `src/db/schema-tours.ts` (new) |
| Contracts (`packages/contracts/src/`) | `analysis.ts`, `observations.ts` (new), `media.ts` (new) | `places.ts` (additive), `catalog.ts`, `suitability.ts` (new) | `tours.ts`, `capture.ts` (new) |
| Other backend | — | `packages/engine/**` | `seed/pilot/tours/**`, the manifest loader script |
| iOS (`accesslens-app/AccessLensKit/Sources/`) | `SpatialKit/`, `LensFeature/` (new), `CaptureFeature/` (new: save-to-place + publish) | `ExploreFeature/`, `PlaceFeature/`, `ProfileFeature/` | `TourFeature/` (new); new files in `CaptureFeature/` **after** Phase 02 has committed its save-to-place flow |
| Docs | `phases/phase-02-…md`, its row in [STATUS §9](STATUS.md#9-phases-0204-progress) | `phases/phase-03-…md`, its row | `phases/phase-04-…md`, its row |

Anything not listed (e.g. `app.module.ts`, `src/db/schema.ts`, `Package.swift`, the app target `AccessLens/`, `project.yml`, `DesignSystem/`, `Domain/`, `APIClient/`, `07`, `06`, `17`) is **shared**: small additive edits only (§3).

## 3. Shared files

- Keep edits to shared files minimal and additive (register a module, add a target, add a new file). Do not reorganise, rename or reformat shared code.
- `Domain/`, `DesignSystem/`, `APIClient/`: add **new files** (e.g. `Domain/Profile.swift`, `APIClient/Mapping+Tours.swift`); change an existing type only when necessary and only additively.
- **Committing a shared file that another session has also changed:** stage only your hunks — `git diff <file> > /tmp/x.patch`, delete the other session's hunks from the patch, `git apply --cached /tmp/x.patch`, then `git commit -m "…"` (no pathspec, so only the index is committed). Check with `git diff --cached` first.
- Strings: put user-facing strings in the **feature module's own** `Resources/Localizable.xcstrings` (English + Turkish), loaded with `Bundle.module`, not in the app target's catalog.
- Docs owned by nobody (06, 07, 17, STATUS outside your row): exact-string edits of the lines you need, never whole-file rewrites.

## 4. Database migrations

- Migrations are **hand-written custom migrations**, one session at a time:
  1. Take the lock: `mkdir accesslens-backend/drizzle/.lock` (fails if another session holds it — wait and retry; never delete someone else's lock).
  2. `pnpm drizzle-kit generate --custom --name=<phase>_<what>` (e.g. `p02_scans`), write the SQL for **your tables only** (constraints, indexes and CHECKs from [06 §4–5](06-data-model.md#4-schema-postgresql-17-with-postgis), enum lists from `@accesslens/contracts`).
  3. Apply to the dev DB (`pnpm db:migrate`) and to your test DB, run your tests.
  4. Commit the `.sql`, `drizzle/meta/_journal.json` and your schema file **immediately**, then `rmdir accesslens-backend/drizzle/.lock`.
- Never edit or renumber a committed migration. Never run `pnpm db:generate` (the non-custom one): it would pick up other sessions' unfinished tables.

## 5. Contracts (v0 is frozen — changes are additive only)

- Add new schemas/paths in your own contract file; do not rename or remove fields, change types, or make optional fields required.
- After a change: `pnpm --filter @accesslens/contracts build && pnpm --filter @accesslens/contracts export:openapi`, then `accesslens-app/scripts/sync-openapi.sh`; commit your source files **with** the regenerated `openapi.json` and its iOS copy, and append one line to §10.
- `openapi.json` is generated from the whole working tree. If `git diff` shows it contains another session's not-yet-committed schemas, wait until they commit theirs (or commit only once your own are the only difference).

## 6. Per-session resources (do not use another session's)

| | Phase 02 | Phase 03 | Phase 04 |
|---|---|---|---|
| Local API port for your own runs | 3320 (`PORT=3320 pnpm dev`) | 3330 | 3340 |
| Integration test database | `accesslens_test_p02` | `accesslens_test_p03` | `accesslens_test_p04` |
| Simulator | iPhone 17 Pro | iPhone 17 | iPhone Air |
| `xcodebuild -derivedDataPath` | `accesslens-app/DerivedData/p02` | `…/p03` | `…/p04` |

- Test database: once, `pnpm db:create-test accesslens_test_p0X`; then `TEST_DATABASE_URL=postgres://…/accesslens_test_p0X pnpm test` (same credentials as `.env`'s `TEST_DATABASE_URL`, only the database name differs). Never point tests at `accesslens_test` or the dev database `accesslens`.
- Build iOS with `xcodebuild … -derivedDataPath <yours> -skipPackagePluginValidation`; do not run `swift test` inside `AccessLensKit/` (its `.build/` would be shared).
- The **dev database** (`accesslens` on 5433) and its seed are shared: add rows only through your migrations, seeds or the API; never truncate or reseed destructively.
- Do not touch PostgreSQL on port 5432 or the Docker container's configuration.

## 7. The shared device server (3310 + ngrok)

- The physical iPhones reach `https://publisher-facing-congrats.ngrok-free.dev` → `127.0.0.1:3310`. It runs the **whole working tree**.
- If it is not running: in `accesslens-backend/`, `pnpm build && pnpm start` (port 3310 from `.env`) and `ngrok http 127.0.0.1:3310`.
- Restart it only when `pnpm typecheck` and `pnpm test` pass for the whole tree. If another session's unfinished code breaks the build, do not fix their files — use your own port or wait.
- **Physical devices are used by one session at a time**; ask the founder before installing on a phone. Devices: iPhone 13 (iOS 26.6, no LiDAR — Tier B), iPhone 15 (no LiDAR — Tier B, iOS not yet checked), iPhone 18 Pro Max (LiDAR — Tier A, iOS not yet checked; if it is on iOS 27.x, Xcode 26.4 cannot deploy to it — ask the founder, see [ADR-009](17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices)). Every feature must work on Tier B; LiDAR is an enhancement detected at runtime ([09 §2](09-spatial-experience.md#2-device-tiers)).

## 8. Dependencies

- npm: `pgrep -fl pnpm` first; add with `pnpm add -E …` (root = API) or `pnpm --filter <pkg> add -E …`; commit `package.json` and `pnpm-lock.yaml` together right away.
- Swift packages: adding one edits the shared `Package.swift` and `Package.resolved` — keep it rare and commit promptly.

## 9. Cross-phase hand-offs

| Needed by | Comes from | Until it lands |
|---|---|---|
| Phase 03 facts from observations (P03-T03) | Phase 02 `observations` migration (P02-T01) — **Phase 02 does this first and commits it early** | Engine, catalog, profiles and map work need nothing from 02; use clearly labelled fixture facts |
| Phase 04 presigned uploads (P04-T03) | Phase 02 `media/` pipeline (P02-T02) | Tour tables, tour API, viewer and photos first |
| ~~Phase 04 capture flow (P04-T09)~~ | Moved to Phase 02 as P02-T19 by [ADR-021](17-decisions-and-open-questions.md#adr-021--places-are-created-at-capture-time-not-entered-by-hand) (2026-11-27): place + floor + checkpoint creation at capture time | Phase 04 does not build the iOS flow; P04-T11 connections still use Phase 04's `checkpoints/` |
| Phase 02 capture flow creating a checkpoint/floor (P02-T19) | Phase 04 `checkpoints/` backend: `POST /v1/places/{id}/checkpoints` (with floor by `floorLevelIndex`, [07 §4.5](07-api-and-ai-contracts.md#45-checkpoints-and-connections)) — **Phase 04 commits this early** | Phase 02 builds place creation (`POST /v1/places`) and the iOS flow first; checkpoint creation joins when the endpoint lands |
| Phase 04 measurements (P04-T10, P1) | Phase 03 `measurements` table (P03-T03) | Skip until it lands |
| Phase 04 hotspots → published observations | Phase 02 publish (P02-T06) | Author hotspots against fixture observations, labelled; relink in Phase 05 |

Check `git log --oneline -- <path>` to see whether a hand-off has landed. Do not implement another phase's part yourself.

## 10. Contract and schema change log (append one line per change)

| Date/time | Phase | Change (paths, schemas, tables) | Commit |
|---|---|---|---|
| 2026-11-27 20:31 | 02 | Migration `0004_p02_lens`: tables `scans`, `media_assets`, `scan_frames`, `ai_analyses` (+ `scene_type`, `is_fixture`), `observations` (06 §5 trust constraints; `connection_id` **without FK** — Phase 04 adds `observations_connection_id_checkpoint_connections_id_fk`), `spatial_anchors`; Drizzle defs `src/db/schema-lens.ts`; contracts `media.ts`, `observations.ts` (enum lists only, no OpenAPI change) | `fb0c5a0` |
| 2026-11-27 20:36 | 04 | Contracts `tours.ts`, `capture.ts` (new): `TourSummary/List/Detail/Node/Link`, `Hotspot`, `TourAnchor` (oneOf `ImageAnchor`/`SphericalAnchor`), `LocalizedText {en,tr}`, `TourNodeSummary`, authoring requests, `PublishTourRequest`; `CheckpointList`, `CreateCheckpointRequest`, `CheckpointConnection(List)`, `CreateConnectionRequest`, `CreatePlaceRequest`, `DuplicateCandidate`. Paths: `POST /v1/places`, `GET/POST /v1/places/{id}/checkpoints`, `GET/POST /v1/places/{id}/connections`, `GET /v1/places/{id}/tours`, `GET /v1/tours/{id}`, `POST /v1/tours`, `POST /v1/tours/{id}/nodes|links|hotspots|publish` (routes.ts, openapi.ts additive; openapi.json + iOS copy regenerated) | this commit |
| 2026-11-27 20:40 | 04 | Migration `0005_p04_tours`: tables `checkpoint_connections`, `tours`, `tour_nodes`, `tour_links`, `hotspots` (author text = jsonb `{en,tr}`; anchor CHECKs; one published tour per place+kind); **adds FK `observations_connection_id_checkpoint_connections_id_fk`** (Phase 02's request); Drizzle defs `src/db/schema-tours.ts` | `5df3b60` |
| 2026-11-27 20:50 | 02 | Contracts: `observations.ts` (`Observation`, `ObservationAttributes` incl. human-only `stepFreeRoute`/`via`/`status`/`designated`, `ReviewObservationRequest`, `CreateManualObservationRequest`, `RecordAnchorRequest`/`AnchorRecorded`, `PublishScanRequest`/`PublishScanResponse`, `TemporalClass`, `PlacementMethod`, `SpatialFrameKind`, `FEATURE_ATTRIBUTE_KEYS`), `analysis.ts` (`ScanDetail`, `ScanFrameSummary`, `AnalysisSummary`); routes `getScan`, `deleteScan`, `createManualObservation`, `publishScan`, `reviewObservation` (PATCH), `recordObservationAnchor`; `ROUTES` method type widened to PATCH/PUT/DELETE; openapi.json + iOS copy regenerated | see `git log -- accesslens-backend/packages/contracts/src/observations.ts` |
| 2026-11-27 20:55 | 02 | Migration `0006_p02_ai_fields`: `observations.ai_visibility`, `observations.ai_limitations text[]`, `ai_analyses.scene_text_flagged` | see `git log -- accesslens-backend/drizzle/0006_p02_ai_fields.sql` |
| 2026-11-27 20:46 | 04 | **Endpoints live (hand-off for P02-T19):** `POST /v1/places/{placeId}/checkpoints` (`CreateCheckpointRequest`: `type`, `name`, `floorLevelIndex?` — creates the floor if missing, label `floorLabel` or the number — `floorLabel?`, `isPrimaryEntrance?` (entrance only, one per place → 409), `onMainRoute?`, `location?`; contributor only, 403 otherwise; 409 on an inactive place), `GET /v1/places/{placeId}/checkpoints`, `GET/POST /v1/places/{placeId}/connections`. Module `src/checkpoints/` (exports `CheckpointsService`, `CheckpointsRepository`). Note: the `POST /v1/places` contract (`CreatePlaceRequest`, `DuplicateCandidate`, route `createPlace`) is already in `capture.ts`/OpenAPI since `b5a922a` — Phase 02 implements it (ADR-021); Phase 04 will not write `places-write.*` | `2e64664` |
| 2026-11-27 21:10 | 03 | Migration `0007_p03_facts`: tables `measurements` (FK observations ON DELETE CASCADE; + CHECK `measurements_unit_matches_quantity`, value ≥ 0), `verifications` (UNIQUE observation+verifier+verdict, FK `media_assets`), `reviews` (UNIQUE place+author, answers is object); Drizzle defs `src/db/schema-facts.ts`; contracts `facts.ts` (enum lists `MEASUREMENT_QUANTITIES/UNITS/METHODS`, `MEASUREMENT_UNITS_BY_QUANTITY`, `VERIFICATION_VERDICTS`, `REVIEW_MODERATION_STATES`; no OpenAPI change). **Hand-off: Phase 04 P04-T10 can use `measurements` now.** | `7d48179` |
| 2026-11-27 21:20 | 02 | Contracts: `PublishSkip.code` + `fixture_data` (additive enum value); config vars `GEMINI_BASE_URL`, `ANALYSES_PER_DAY_GUEST`, `ANALYSES_PER_DAY_CONTRIBUTOR`, `ANALYSES_PER_MINUTE`, `AI_DAILY_BUDGET_USD` | `5f688c0` |
| 2026-11-27 21:05 | 04 | Contracts (additive): `CreateUploadRequest`, `UploadCreated`, `UploadCompleted`, `MediaIdParams`; paths `POST /v1/media/uploads`, `POST /v1/media/{mediaId}/complete`; `Hotspot.observation.attributes` → `ObservationAttributes` (Phase 04's own schema, no client shipped). Backend: `src/media/uploads.*` (signed PUT for the local driver; signed read URLs `/v1/media/{id}/content?v=display\|thumb&exp&sig`, relative to the API base — usable by other phases via `MediaUrlSigner` exported from `UploadsModule`), `src/tours/*`, `pnpm tour:load`. openapi.json exported from HEAD + Phase 04 only (Phase 03's uncommitted schemas not included) | `dabf858` |
| 2026-11-27 21:10 | 04 | **Request to Phase 03 (no Phase 04 edit of `places/`):** (1) `hasTour` in `PlaceSummary`/`PlaceDetail` is still hard-coded `false` — tours are live (`tours.status = 'published'`; hide `is_fixture` tours in production); e.g. `EXISTS (SELECT 1 FROM tours t WHERE t.place_id = p.id AND t.status = 'published' AND (\$includeFixtures OR NOT t.is_fixture))`. Do not import `ToursModule` into `PlacesModule` (circular). (2) Place detail needs an injectable slot (e.g. a `ViewBuilder`/closure for extra sections) so the app target can show TourFeature's `TourEntryView(placeID:)` there (ADR-016: tours under place detail) | — |
| 2026-11-27 21:25 | 03 | Contracts (additive): `suitability.ts` (`NeedsProfile`, `ProfileParameters`, `ProfileSettings` object R01–R14, `EvaluateSuitabilityRequest/Response` (+ `notFound`), `SuitabilityResult`, `RequirementResult`, `SuitabilitySummary`, enums `RequirementId`, `Importance`, `RequirementState`, `SuitabilityStatus`, `ReasonCode`, `NoteCode`, `ProfileDoorOperation` incl. `no_door`), `catalog.ts` (`Catalog` …), `places.ts` (`PlaceFact`, `PlaceSources`, **optional** `PlaceDetail.facts/sources/factsAsOf`, `QueryPlacesRequest/Response`, `PersonalPlaceSummary`, `SearchPlacesQuery`). Paths `GET /v1/catalog`, `POST /v1/places/query`, `GET /v1/places/search`, `POST /v1/suitability/evaluate`; openapi.json + iOS copy regenerated. `hasTour` now real (published tours; fixture tours hidden in production) — Phase 04 request done | `e52757a`, `0508c23` |
| 2026-11-27 22:20 | 03 | iOS: place detail slot — `PlaceDetailView(placeID:, extraSections:)` (PlaceFeature); the app target (`AccessLens/ExploreTab.swift`) passes TourFeature's `TourEntryView(placeID:)` into it, shown under the personal result card. Environment keys `suitabilityService`, `activeProfile` (APIClient `ServiceEnvironment+Suitability.swift`); Domain additive: optional `PlaceDetail.facts/sources/factsAsOf/hasTour/evidence`, `SuitabilitySummary.lead`. Phase 04 request (2) done | `328ed55` |
| 2026-11-27 22:40 | 03/04 (session hackathon-e5) | Contracts `facts.ts` (additive): `CreateMeasurementRequest`, `Measurement` (`usedForResults`), `CreateVerificationRequest`, `VerificationRecorded`, `MEASUREMENT_QUANTITIES_BY_FEATURE`, `RESULT_ELIGIBLE_MEASUREMENT_METHODS`; routes `createMeasurement` `POST /v1/observations/{id}/measurements`, `createVerification` `POST /v1/observations/{id}/verifications`; backend `src/observations/observation-facts.service.ts` (maintains `observations.verification_level`); openapi.json + iOS copy regenerated. No migration | `b701ce7` |
| 2026-11-27 23:50 | 05 (session hackathon-e5b) | Contracts `chain.ts` (new, additive): `CheckpointChain` (`placeId`, `startCheckpointId` = primary else first entrance, `steps[]`, `unreached[]`, `isFixture`, `factsAsOf`), `ChainStep` (`position`, `via {connectionId, fromCheckpointId, mode}` or null), `ChainCheckpoint` (`checkpoint`, `floorLabel`, `facts: PlaceFact[]` = place-detail general facts of that checkpoint); route `getPlaceChain` `GET /v1/places/{placeId}/chain` (BFS over `checkpoint_connections`; one-way links followed from→to only; links are not usability evidence); backend `src/checkpoints/chain*.ts`; openapi.json + iOS copy regenerated. No migration (P05-T06) | see `git log -- accesslens-backend/packages/contracts/src/chain.ts` |
| 2026-11-28 01:10 | Live 2.0 | Contracts `live.ts` (new, additive): `LiveFrameMeta`, `LiveLocalDetection`, `LiveObservation`, `LiveAnalysisResponse`, enums `LiveCategory`, `LiveKind`, `LivePathRelation`, `LiveImpact`, `LiveVisibility`, `LiveNeed`, `LiveNotice`; route `analyzeLiveFrame` `POST /v1/live/frames` (multipart, **stateless**: no rows, no media); backend `src/live/*`, prompt `live-2026.11-1`, `GeminiAnalysisProvider.generateStructured`; config `LIVE_ANALYSES_PER_MINUTE`, `LIVE_ANALYSES_PER_DAY`; openapi.json + iOS copy regenerated. No migration (docs/live-2/04) | see `git log -- accesslens-backend/packages/contracts/src/live.ts` |
