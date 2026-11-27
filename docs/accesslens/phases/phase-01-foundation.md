# Phase 01 — Foundation (Walking Skeleton)

> **Phase status:** DONE — exit gate passed on the iPhone with the real pilot place (see §9 and [STATUS](../STATUS.md)) · **Last updated:** 2026-11-27
> **Read first:** [README](../README.md) → [12 Roadmap](../12-roadmap.md) → [13 Hackathon execution](../13-hackathon-execution.md) → this file → [05 Architecture](../05-system-architecture.md) · [06 Data model](../06-data-model.md) · [07 API](../07-api-and-ai-contracts.md) · [17 Decisions](../17-decisions-and-open-questions.md) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

Produce the thinnest end-to-end path that proves the toolchain and contract: **the iOS app on the team's real iPhone lists a seeded real place from the AccessLens API over HTTPS**, and the contract (v0) is frozen so that Tracks A–D can build in parallel. No user-facing value yet; it removes the riskiest unknowns (device/Xcode match, networking, database on Apple Silicon, client generation).

## 2. Scope

**In:** repository and workspace; PostgreSQL 18 + PostGIS on port 5433; NestJS 12 skeleton with config validation, logging, request IDs, problem details, health/ready, rate limiting; Drizzle migrations for identity, places, floors, checkpoints; contracts package and OpenAPI export; guest auth and invite redemption; seed (real pilot place + checkpoints, fixture place FX-01); places list/detail endpoints; iOS app shell (three tabs), design tokens, generated client, Keychain tokens; HTTPS reachability from the device; fixture analysis provider and frozen analysis contract.

**Out:** AR, AI calls, map UI beyond a list, engine, tours (Phases 02–04).

## 3. Dependencies, assumptions, entry criteria

- **Entry criteria:** founder approval of Phase 01 and ADR-002, 003, 004, 009, 015 ([17](../17-decisions-and-open-questions.md)); kickoff assumptions A1–A12 recorded ([13 §1](../13-hackathon-execution.md#1-assumptions-to-confirm-at-the-start)).
- **Assumptions:** the development Mac as inspected (macOS 26.5.1, Xcode 26.4, Node 24.22, pnpm 11.9, Docker installed but not running, PostgreSQL 17 on 5432, cloudflared/ngrok installed); at least one iPhone the chosen Xcode can deploy to.
- **Rules:** do not stop, reconfigure or reuse the existing PostgreSQL on 5432. Secrets never committed.

## 4. Tasks

Effort is a rough estimate in hours for one person.

| ID | Task | Priority | Owner | Effort | Depends on | Parallel |
|---|---|---|---|---|---|---|
| P01-T01 | Kickoff checks: iPhone iOS version (Settings › General › About); run a blank SwiftUI app from the chosen Xcode on it; Apple ID signing; record in STATUS | P0 | iOS lead | 0.25 | — | T02–T04 |
| P01-T02 | Repository already exists (`main`, GitHub remote); create the layout per [05 §8](../05-system-architecture.md#8-repository-layout), `.gitignore`, `.env.example` (names only), pnpm workspace rooted at `accesslens-backend` with `packages/contracts` and `packages/engine` | P0 | Backend | 0.25 | — | T01 |
| P01-T03 | Database on 5433: Docker Compose service from `postgres:18` + PGDG PostGIS package (arm64), or Homebrew `postgresql@18` + `postgis`; enable `postgis`, `pg_trgm`, `citext` | P0 | Backend | 0.5–1 | T02 | T04 |
| P01-T04 | NestJS 12 + Fastify skeleton: zod-validated config, pino with redaction, `X-Request-Id`, RFC 9457 filter, `/v1/health`, `/v1/ready`, throttler | P0 | Backend | 0.5–1 | T02 | T03 |
| P01-T05 | `accesslens-backend/packages/contracts`: zod schemas (auth, places list/detail, problem details, analysis contract v0 from [07 §4.6 and §5.3](../07-api-and-ai-contracts.md#46-scans-and-keyframe-analysis)); export `openapi.json` (3.0.3); verify Swift OpenAPI Generator builds the client | P0 | Backend + iOS | 0.5–1 | T04 | T09 |
| P01-T06 | Drizzle (0.45.x pinned) schema + migrations: `users`, `auth_sessions`, `invite_codes`, `places`, `place_external_refs`, `place_floors`, `checkpoints` with constraints and indexes from [06 §4](../06-data-model.md#4-schema-postgresql-17-with-postgis) | P0 | Backend | 0.5–1 | T03 | T04 |
| P01-T07 | Auth: `POST /auth/guest`, `/auth/refresh` (rotation, reuse detection), `/auth/invite/redeem`, `/me`; invite-code creation script | P0 | Backend | 0.5–1 | T06 | T08 |
| P01-T08 | Places: `GET /places?bbox`, `GET /places/{id}` (minimal), spatial repository module with parameterised SQL | P0 | Backend | 0.5 | T06 | T07 |
| P01-T09 | Seed script: real pilot place(s) and checkpoint names from Track D (real coordinates set on the map by the team); FX-01 fixture place with `is_fixture = true` away from real buildings | P0 | Backend + Data | 0.25–0.5 | T06 | T08 |
| P01-T10 | iOS project: SwiftUI `App`, deployment target iOS 18.0, three tabs, local package `AccessLensKit` (DesignSystem, Domain, APIClient, SpatialKit, feature targets), xcconfigs with `API_BASE_URL`, usage strings, `PrivacyInfo.xcprivacy`, `Localizable.xcstrings` (EN/TR), generated launch screen | P0 | iOS | 0.5–1 | T01 | T05 |
| P01-T11 | DesignSystem tokens and components (colours from [04 §7](../04-ux-and-design-system.md#7-design-tokens), status badge, empty/error views) | P0 | iOS | 0.5 | T10 | T12 |
| P01-T12 | APIClient: generated client, auth middleware, Keychain token store, guest bootstrap on first launch; Explore shows a list of places | P0 | iOS | 0.5–1 | T05, T10 | T11 |
| P01-T13 | HTTPS reachability: deploy (Fly/Render + Neon) or `cloudflared tunnel --url http://localhost:<port>`; set the Demo xcconfig; build badge in Me | P0 | Backend | 0.25–0.5 | T08 | T12 |
| P01-T14 | Fixture analysis provider returning the frozen contract (labelled `isFixture: true`), so Track A can build before the real provider is ready | P0 | Backend | 0.25 | T05 | — |
| P01-T15 | Gate run on the device; update STATUS with evidence (screenshot description, versions, URL type) | P0 | Lead | 0.1 | all | — |

## 5. Expected behaviour and non-happy paths

- The API refuses to start with missing or invalid configuration and names the missing variable (never its value).
- First launch creates a guest session silently; if the API is unreachable, Explore shows the error state with Retry and the build badge shows which URL is used.
- If the device cannot be deployed to (T01 fails): follow [ADR-009](../17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices) (macOS 26.6.x + Xcode 27.2, or another Mac/device) before anything else.
- If PostGIS on Apple Silicon fails in Docker: use the Homebrew route on 5433.

## 6. Tests and verification

- API: integration tests against the 5433 database for migrations-from-empty, guest/refresh/reuse detection, invite redemption, bbox query (lon/lat order test).
- Contract: response validation against `openapi.json`; the Swift package builds with the generated client.
- iOS: a unit test decoding a recorded place list; the app launches on the device.
- Manual: `curl https://<url>/v1/ready` returns OK; the device shows the seeded place.

## 7. Definition of done and exit gate

**Exit gate:** on the physical iPhone, the app lists the seeded real place over HTTPS; `openapi.json` committed; contract v0 announced to the team; STATUS updated with what was verified. Carry forward: base URL, invite codes for demo contributors, seed IDs.

## 8. Risks

| Risk | Mitigation |
|---|---|
| Device/Xcode mismatch | T01 first; ADR-009 path |
| Generator incompatibility | Fallback to hand-written `Codable` + contract test |
| Tunnel instability | Deploy early; keep tunnel as fallback |
| Port conflicts with existing services | Use 5433 and a non-default API port |

## 9. Task status (2026-11-27)

Evidence for each item is in [STATUS §8](../STATUS.md#8-phase-01-evidence-2026-11-27).

| ID | Status | Note |
|---|---|---|
| P01-T01 | DONE | iPhone 13 on iOS 26.6; blank app built with Xcode 26.4, installed and launched; the founder confirmed the screen |
| P01-T02 | DONE | Repository already existed (`main`, GitHub); pnpm workspace in `accesslens-backend/`; founder chose direct commits to `main` |
| P01-T03 | DONE | PostgreSQL 18.7 + PostGIS 3.7.0, arm64 Docker image, port 5433; `accesslens_test` database |
| P01-T04 | DONE | NestJS 12.6.3 + Fastify; config, logging, request IDs, problem details, health/ready, throttling |
| P01-T05 | DONE | Contract v0 frozen; `openapi.json` 3.0.3 committed; Swift OpenAPI Generator 1.14.4 builds the client (probe and app) |
| P01-T06 | DONE | Drizzle 0.45.4 migrations 0000–0003 apply from empty |
| P01-T07 | DONE | Guest, refresh rotation with reuse detection, invite redemption, `/me`; invite script |
| P01-T08 | DONE | Bbox list and detail in one raw-SQL repository; the 06 §6.1 viewport query was corrected (planar envelope) |
| P01-T09 | DONE | FX-01 fixture + real pilot place "İAÜ Florya Kampüsü — T Blok" (floor -2, checkpoint "Sınıf 19") from the founder's on-site GPS reading, committed in `accesslens-backend/seed/pilot/pilot-place.json` (private repo) |
| P01-T10 | DONE | xcodegen project, iOS 18.0, three tabs, `AccessLensKit`, xcconfigs, privacy manifest, EN/TR catalog |
| P01-T11 | DONE | Tokens and components; increased-contrast variants deferred to Phase 06 as 04 §7.1 schedules |
| P01-T12 | DONE | Generated client, auth middleware, Keychain, guest bootstrap, Explore list |
| P01-T13 | DONE | HTTPS via **ngrok** tunnel (cloudflared blocked by the network); Demo xcconfig; build badge |
| P01-T14 | DONE | Fixture analysis provider returning contract v0 (`isFixture: true`); scans kept in memory until Phase 02 |
| P01-T15 | DONE | Gate run on the iPhone: Explore lists the real T Blok place (no fixture label) and FX-01 (labelled) over HTTPS |

