# 05 — System Architecture

> **Status:** proposed architecture (planning, nothing built) · **Last updated:** 2026-11-27
> **Owns:** system context, iOS and backend module structure, runtime flows, infrastructure, local development and demo networking, repository layout, architectural trade-offs.
> **Related:** [03 Feasibility](03-technical-feasibility.md) (evidence and versions) · [06 Data model](06-data-model.md) · [07 API & AI contracts](07-api-and-ai-contracts.md) · [10 Security](10-security-privacy-and-trust.md) · [16 Cost & operations](16-cost-and-operations.md) · decisions in [17](17-decisions-and-open-questions.md).

---

## 1. Context

```mermaid
flowchart LR
  U((Person with mobility needs<br/>or contributor)) --> IOS[AccessLens iOS app<br/>Swift · SwiftUI · ARKit · RealityKit · MapKit]
  IOS -->|HTTPS JSON, OpenAPI v1| API[AccessLens API<br/>TypeScript · NestJS on Fastify<br/>modular monolith]
  IOS -->|map tiles, place search| APPLE[Apple Maps services<br/>via MapKit]
  API --> DB[(PostgreSQL + PostGIS)]
  API --> OBJ[(S3-compatible object storage)]
  API -->|one keyframe per request| AI[Multimodal AI provider<br/>behind an adapter]
  OSM[(OpenStreetMap extract<br/>one-time, campus bbox)] -.->|import script, ODbL| API
  FUT[Future Android / web clients] -.-> API
```

- **One backend, one contract.** All clients talk to the same versioned REST API; the AI provider and storage sit behind backend interfaces and are never called from the app.
- **The app owns the real-time experience** (camera, tracking, rendering, anchoring maths, map rendering). **The backend owns truth** (places, evidence, provenance, evaluation) and every secret.
- **No Firebase, no Swift backend, no microservices** ([ADR-002](17-decisions-and-open-questions.md#adr-002--backend-typescript-nestjs-modular-monolith)).

## 2. Architectural drivers

| Driver | Consequence |
|---|---|
| Honest, traceable data | Evidence and human decisions stored separately from derived facts; constraints enforce publication rules ([06 §5](06-data-model.md#5-constraints-that-enforce-trust-rules)) |
| Privacy | Profiles evaluated statelessly; private-by-default captures; metadata stripping; short retention ([10](10-security-privacy-and-trust.md)) |
| Accessibility of the app | Native SwiftUI components; every spatial feature has a list or text equivalent ([04 §8](04-ux-and-design-system.md#8-accessibility-requirements-for-the-app-itself)) |
| Demo reliability in one day | Few moving parts: synchronous analysis, no queue, no cache server, one database; fixture provider for offline fallback |
| Evolvability | Provider adapter, storage adapter, OpenAPI contract, versioned catalog and engine, modular monolith boundaries that could become services later if ever needed |

## 3. iOS application

### 3.1 Modules

One app target plus one local Swift package with several library targets. Files added to a package never touch the `.pbxproj`, which avoids merge conflicts when two people work on the app at once.

| Module | Responsibility | Depends on |
|---|---|---|
| `AccessLensApp` (app target) | Composition root, tab navigation, dependency container, configuration (API base URL per build configuration), Info.plist usage strings | all feature modules |
| `DesignSystem` | Colour and type tokens, status badge, pins, buttons, empty/error state views, accessibility helpers | — |
| `Domain` | Pure Swift models (Place, Checkpoint, Observation, Measurement, Profile, SuitabilityResult, Tour), status and copy mapping, profile editing rules, no UIKit/ARKit | — |
| `APIClient` | Generated OpenAPI client and types, auth token handling (Keychain), request ID logging, retry and error mapping to domain errors | Domain |
| `SpatialKit` | AR session wrapper, keyframe capture, orientation and intrinsics maths, region-to-anchor resolver, marker projection, image encoding, face blur (P1) | Domain |
| `ExploreFeature` | Map/list, search, filters, place preview | DesignSystem, Domain, APIClient |
| `PlaceFeature` | Place detail, personal result, facts, reviews, chain view (P1) | DesignSystem, Domain, APIClient |
| `LensFeature` | Live AR screen, findings tray, finding detail, photo mode | SpatialKit, DesignSystem, Domain, APIClient |
| `CaptureFeature` | Save-to-place flow, checkpoints, measurements, publish | DesignSystem, Domain, APIClient |
| `TourFeature` | Photo walkthrough and 360° viewers, text tour | DesignSystem, Domain, APIClient |
| `ProfileFeature` | AccessDNA editor, profile storage on the device | DesignSystem, Domain |
| `ReportFeature`, `ImpactFeature` | Report drafting and PDF rendering; impact counts (P1) | DesignSystem, Domain, APIClient |

Dependency rule: features never import each other; navigation between features goes through the app target's router. `Domain` has no dependencies, so its logic is unit-testable without a device.

### 3.2 State, concurrency and dependency injection

- **State:** `@Observable` view models per screen, owned by the view; plain value types in `Domain`. No third-party architecture framework: it would cost hackathon time without solving a problem we have.
- **Dependency injection:** protocol-typed services (`PlacesService`, `AnalysisService`, `ProfileStore`, `LocationService`, `ARSessionService`) passed through the SwiftUI environment; tests and previews inject fakes; a fixture configuration runs the whole app against the fixture API.
- **Concurrency:** UI on the main actor; keyframe processing in a dedicated actor (copy from `ARFrame`, orient, encode); networking with `async`/`await` and task cancellation tied to view lifetime. AR delegate callbacks copy what they need and hop to the right actor; `ARFrame` objects are never stored ([09 §3.2](09-spatial-experience.md#32-keyframe-capture)).
- **Swift language mode:** Swift 6 with the defaults of a new Xcode 26 app project. If strict-concurrency friction with ARKit delegates threatens the schedule, `SpatialKit` alone may drop to Swift 5 mode with a recorded TODO.

### 3.3 Local persistence

| Data | Store | Reason |
|---|---|---|
| Access and refresh tokens | Keychain | Credentials |
| Needs profiles | JSON file in Application Support with complete file protection and **`isExcludedFromBackup = true`** | Small, Codable, private; no server copy; kept out of iCloud backups because App Store guideline 5.1.3(ii) forbids storing personal health information in iCloud [PRV-31] |
| Settings and consent flags | `UserDefaults` | Simple flags (declared in the privacy manifest) |
| Place and tour responses | `URLCache` with ETags; last viewport result kept in memory | Enough for the demo's offline states |
| Draft captures while offline | Phase 06 (SwiftData or SQLite after evaluation) | Not needed for P0 |

### 3.4 Minimum deployment target and devices

**iOS 18.0 minimum**, built with whichever Xcode can deploy to the team's devices (Xcode 26.4 for iOS 26.x devices; Xcode 27.2 for iOS 27.x). iOS 18 provides `RealityView` with a virtual camera, `SpatialTrackingSession`, the Swift Vision API and persistable `MKMapItem.identifier`; newer APIs go behind `#available`. No iOS 27-only API is used during the hackathon. Decided in [ADR-009](17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices) from the evidence in [03 §2](03-technical-feasibility.md#2-apple-platform). Device tiers are in [09 §2](09-spatial-experience.md#2-device-tiers).

## 4. Backend

### 4.0 Stack (verified versions, 2026-11-27 — see [03 §5](03-technical-feasibility.md#5-backend-data-and-infrastructure))

TypeScript on **Node.js 26 LTS** in containers and CI (the dev Mac's Node 24.22 is acceptable for the hackathon); **NestJS 12** with the Fastify adapter; request validation with zod 4 through NestJS's built-in Standard Schema support; **Drizzle ORM 0.45.x** (pinned) for tables and migrations, with spatial queries in hand-written SQL ([ADR-004](17-decisions-and-open-questions.md#adr-004--orm-and-spatial-data-access)); **PostgreSQL 18 + PostGIS 3.7**; sharp for images; pino for logs; pnpm workspaces.

### 4.1 Modules (NestJS, one process)

| Module | Responsibility |
|---|---|
| `config` | Environment variables validated with zod at start-up; the process refuses to start on invalid config; secrets never logged |
| `auth` | Guest sessions, token issue/refresh/rotation, invite redemption, role guard |
| `users` | Current user, pseudonymous handles, account deletion |
| `catalog` | Requirement catalog, templates, feature registry, mitigation library, reference values |
| `places` | Places, external references (Apple Place IDs only; OSM element references), search, viewport/nearby queries (PostGIS repository with raw parameterised SQL); optional campus OSM import into a separate `osm` schema |
| `checkpoints` | Floors, checkpoints, connections, chain queries |
| `scans` | Scans, frames, multipart keyframe intake, idempotency |
| `analysis` | Provider adapters, prompt files, schema validation, post-processing, budget and rate control, fixture provider |
| `observations` | Lifecycle (confirm/correct/reject/publish), measurements, verifications, tier maintenance |
| `suitability` | Calls the pure `@accesslens/engine` package with resolved facts; never persists profiles |
| `media` | Presigned uploads, completion checks, metadata stripping and thumbnails (sharp), retention purge |
| `tours` | Tours, nodes, links, hotspots, publish checks |
| `reports` | Report drafting from templates, share/export text |
| `reviews` | Structured reviews |
| `impact` | Append-only events with dedupe keys; summaries |
| `health` | Liveness and readiness |

Layering inside a module: controller (HTTP, zod validation) → service (rules, authorization, transactions) → repository (SQL/ORM). Cross-cutting: request-ID middleware, pino structured logging with redaction of `authorization`, profile bodies and image payloads, an RFC 9457 exception filter, rate limiting, and `X-Request-Id` on every response.

### 4.2 Packages shared across apps

| Package | Content |
|---|---|
| `accesslens-backend/packages/contracts` | zod schemas for every request/response, enum registries, exported `openapi.json` |
| `accesslens-backend/packages/engine` | Pure TypeScript evaluation engine and its fixtures ([08](08-accessibility-engine.md)) — no I/O, no framework |

### 4.3 Data and storage

- **PostgreSQL + PostGIS** for all app data; spatial access through one repository module ([ADR-004](17-decisions-and-open-questions.md#adr-004--orm-and-spatial-data-access)).
- **Object storage** behind a `StorageService` interface with two adapters: local filesystem (development, tests, offline demo) and S3-compatible (deployed; Cloudflare R2 recommended in [ADR-010](17-decisions-and-open-questions.md#adr-010--media-storage)). Private buckets only; access through presigned URLs.
- **No Redis/BullMQ in the MVP.** Analysis is synchronous with a bounded deadline. Jobs arrive in Phase 06 for media redaction, asynchronous analysis, retention purges and notifications ([ADR-012](17-decisions-and-open-questions.md#adr-012--synchronous-analysis-first-jobs-later)).

### 4.4 Request flow for an analysis

Validation → auth and rate/budget checks → idempotency lookup `(scanId, clientFrameId)` → metadata-stripping re-encode → private storage write → provider call with deadline → validation and mapping → one database transaction (frame, analysis, suggestions) → response. A failure after the storage write leaves an analysis row with an error status; the orphaned object is removed by the retention purge.

## 5. Infrastructure

| Environment | API | Database | Storage | AI |
|---|---|---|---|---|
| Local development | `pnpm dev` (Node) on the laptop | PostgreSQL 18 + PostGIS on **port 5433** (a Homebrew PostgreSQL 17 already listens on 5432 and must not be touched). Option A: Docker Compose service built from `postgres:18` plus the PGDG PostGIS package (native arm64 — the official `postgis/postgis` images are amd64-only). Option B: Homebrew `postgresql@18` + `postgis` on 5433. | Local filesystem adapter (MinIO is no longer maintained); SeaweedFS `weed mini` if an S3 endpoint is needed for tests | Fixture provider by default; real provider with a development key and a low budget cap |
| Hackathon demo | Small managed container host **or** the laptop behind an HTTPS tunnel ([§6](#6-local-development-and-demo-networking)) | Managed PostgreSQL with PostGIS, or the local Compose database when tunnelling | R2 bucket, or local filesystem when tunnelling | Real provider, paid tier, budget cap |
| Pilot (Phase 08) | Managed container platform in an EU region near Türkiye | Managed PostgreSQL with PostGIS, daily backups, point-in-time recovery | R2 (or equivalent) + CDN | Provider under a data processing agreement; region options reviewed ([10](10-security-privacy-and-trust.md)) |

Hosting choices and prices are in [16 Cost & operations](16-cost-and-operations.md). Nothing is provisioned during planning.

## 6. Local development and demo networking

A physical iPhone must reach the API over HTTPS (App Transport Security), so the options are:

1. **Deployed API with a public HTTPS URL** — preferred for the demo: no dependence on the laptop or venue Wi-Fi beyond the phone's own connection.
2. **HTTPS tunnel to the laptop** (`cloudflared` and `ngrok` are both installed on the development Mac) — quick to set up; the tunnel URL goes into the app's Demo build configuration. Risk: the laptop and its network become part of the demo's critical path.
   *Verified 2026-11-27:* the development network resets TLS to `*.trycloudflare.com` and `*.ngrok-free.dev` by SNI and resets cloudflared's edge connection on port 7844, so the Phase 01 tunnel runs on **ngrok** (`ngrok http 127.0.0.1:3310`, the account's static `*.ngrok-free.dev` domain, stable across restarts). The iPhone reached it over **mobile data**; keep the demo phone on mobile data or a hotspot. The URL lives in the gitignored `accesslens-app/Config/Demo.local.xcconfig`.
3. **LAN IP over plain HTTP** — needs App Transport Security exceptions and the local-network permission prompt; development only, never the demo.

The app reads `API_BASE_URL` from build configuration files (`Debug.xcconfig`, `Demo.xcconfig`, `Release.xcconfig`), so switching does not require code changes. A visible build badge ("DEMO · tunnel" / "DEMO · cloud") in the Me tab removes guesswork on stage.

## 7. Observability

- Structured JSON logs (pino) with request ID, route, status, latency, user ID (never profile contents, tokens or image bytes).
- Every AI analysis row stores provider, model, prompt version, latency, token usage and estimated cost, so evaluation and cost reports are SQL queries ([16](16-cost-and-operations.md)).
- `/v1/ready` reports database, storage and provider-configuration readiness for the pre-demo check.
- Phase 06: error tracking and metrics dashboards.

## 8. Repository layout

The repository already exists (GitHub: `IAU-Startup-Society/hackathon-project`, branch `main`, initial commit 2026-11-27) with two top-level projects. Folders below that are not yet present are created in Phase 01.

```text
hackathon/                          # repository root
├── accesslens-app/                 # iOS app
│   ├── AccessLens.xcodeproj
│   ├── AccessLens/                 # app target: composition root, assets, Info.plist, xcconfigs
│   ├── AccessLensKit/              # local Swift package: DesignSystem, Domain, APIClient, SpatialKit, *Feature
│   └── AccessLensUITests/
├── accesslens-backend/             # API + engine (pnpm workspace root)
│   ├── src/                        # NestJS app (modules as in §4.1), analysis/prompts/
│   ├── drizzle/                    # migrations
│   ├── test/
│   ├── packages/
│   │   ├── contracts/              # zod schemas → openapi.json
│   │   └── engine/                 # pure suitability engine + fixtures/
│   ├── seed/pilot/                 # tour and seed manifests, permission records (large media NOT in git)
│   ├── docker-compose.yml          # PostgreSQL 18 + PostGIS on 5433
│   ├── package.json, pnpm-workspace.yaml
│   └── .env.example                # names only; real .env never committed
├── docs/accesslens/                # this documentation
├── README.md
└── .gitignore
```

The iOS project is not part of the pnpm workspace; it consumes `accesslens-backend/packages/contracts/openapi.json` as a file.

## 9. Trade-offs

| Decision | Chosen | Alternatives | Why | Cost of reversing |
|---|---|---|---|---|
| Backend style | Modular monolith | Microservices; serverless functions | One deployable is the fastest to build, test and demo; module boundaries keep options open | Low–medium |
| Analysis execution | Synchronous with an 18 s deadline | Queue + polling/push | Fewer components on demo day; contract already supports `202` later | Low (same payload) |
| Suitability location | Server-side engine, stateless profile | On-device engine; stored profiles | One implementation for all clients; profile not stored; fixtures allow a future port | Medium |
| Map provider | MapKit display + app-owned places | Google Maps SDK; Mapbox; OSM tiles | Native, no key in the app, good accessibility; the accessibility database is ours anyway | Medium |
| AR host view | RealityKit `ARView` | `RealityView`; SceneKit `ARSCNView` | Direct `ARFrame` access for keyframes ([03 §2](03-technical-feasibility.md#2-apple-platform)) | Low (anchoring maths is independent) |
| Client generation | Swift OpenAPI Generator | Hand-written Codable | Contract drift is caught at build time | Low |
| Storage of media | S3-compatible + local adapter | Database blobs | Large files out of the database; presigned uploads | Low |
| Cache server, jobs | None in the MVP | Redis + BullMQ from day one | Not needed for a single-user demo flow | Low |
