# 17 — Decisions, Assumptions and Open Questions

> **Status:** living record · **Last updated:** 2026-11-27
> **Owns:** architecture decision records (ADRs), assumptions, blockers, the open-question and validation backlog.
> **Rule:** when a decision changes, update the ADR here *and* the owning document; never leave contradictory instructions. Status values: **Founder constraint** (non-negotiable), **Recommended — needs approval**, **Accepted** (approved by the founder), **Superseded**.

On 2026-11-27 the founder accepted ADR-002, 003, 004 (Drizzle), 005 (Gemini), 009 (iOS 18.0) and 015. All other ADRs remain **Recommended — needs approval**; ADR-018 (names) is an open founder decision.

---

## 1. Decision index

| ADR | Title | Status | Blocks |
|---|---|---|---|
| 001 | Native iOS with Swift and SwiftUI | Founder constraint | — |
| 002 | Backend: TypeScript NestJS modular monolith | **Accepted 2026-11-27** | — |
| 003 | PostgreSQL + PostGIS as the system of record | **Accepted 2026-11-27** | — |
| 004 | ORM and spatial data access (Drizzle) | **Accepted 2026-11-27** (founder chose Drizzle over Prisma) | — |
| 005 | AI provider for the MVP behind an abstraction (Gemini) | **Accepted 2026-11-27** | — |
| 006 | No single numeric accessibility score in the MVP | Recommended | 03 |
| 007 | Keyframe analysis with keyframe-pose anchoring and tap-to-place | Recommended | 02 |
| 008 | One node-graph model for tours; photo walkthrough first | Recommended | 04 |
| 009 | iOS deployment target, toolchain and devices (iOS 18.0) | **Accepted 2026-11-27** | — |
| 010 | Media storage | Recommended | 02 |
| 011 | Map and place data strategy | Recommended | 03 |
| 012 | Synchronous analysis first, jobs later | Recommended | 02 |
| 013 | Guest sessions and invite-based contributors | Recommended | 01 |
| 014 | Profiles stay on the device; stateless evaluation | Recommended | 03 |
| 015 | Schema-first contract: zod → OpenAPI 3.0.3 → Swift generator | **Accepted 2026-11-27** | — |
| 016 | Three-tab navigation for the hackathon | Recommended | 01 |
| 017 | English and Turkish from day one | Recommended | 01 |
| 018 | Product and module names | **Open — founder decision** | Pitch |
| 019 | Native RealityKit panorama viewer | Recommended | 04 (P1) |
| 020 | Privacy posture for the hackathon vs public launch | Recommended | 02 |
| 021 | Places are created at capture time, not entered by hand | **Accepted 2026-11-27** (founder) | 02 |

## 2. Architecture decision records

### ADR-001 — Native iOS with Swift and SwiftUI

**Status:** Founder constraint. **Decision:** native iOS app in Swift/SwiftUI with ARKit, RealityKit, MapKit; no React Native, Flutter or web wrapper. **Consequence:** Android/web later as separate clients on the same API ([ADR-015](#adr-015--schema-first-contract-zod--openapi-303--swift-generator)). Pannellum-in-a-web-view is allowed only as an emergency fallback for one viewer, not as an app architecture.

### ADR-002 — Backend: TypeScript NestJS modular monolith

**Context:** founder requires an independent backend (no Firebase, no Swift backend) usable by future clients. **Options:** NestJS monolith; Fastify/Hono minimal service; serverless functions; microservices. **Evidence:** NestJS 12 current with Fastify adapter and built-in Standard Schema validation [GEO-20, GEO-21]. **Decision:** one NestJS 12 process (Fastify adapter) with module boundaries per domain ([05 §4](05-system-architecture.md#4-backend)), Node 26 LTS in deployment. **Consequences:** one deployable, easy demo; boundaries allow later extraction. **Reversibility:** medium. **Reconsider if:** a component needs independent scaling (e.g. media processing at pilot scale).

### ADR-003 — PostgreSQL + PostGIS as the system of record

**Options:** PostgreSQL/PostGIS; document store with geo indexes; SQLite/SpatiaLite. **Evidence:** PostGIS 3.7 supports PG 14–19; managed PostGIS available on Neon, Render, Fly, DigitalOcean [GEO-30, GEO-40–GEO-44]. **Decision:** PostgreSQL 18 + PostGIS 3.7; `geography(Point,4326)` for places; GiST indexes; constraints enforce trust rules ([06](06-data-model.md)). Local database on port 5433, never touching the existing PostgreSQL 17 on 5432. **Reversibility:** low (core). **Reconsider if:** never for the MVP.

### ADR-004 — ORM and spatial data access

**Context:** the founder's preferred starting point is Prisma for relational work plus raw SQL for spatial queries. **Evidence (2026-11-27):** `npm install prisma` now installs the **Prisma 8 release candidate** (a rewrite with a new contract file, no generated client, PostGIS through an extension); Prisma 7.10.1 is the latest stable but represents geometry as `Unsupported` fields absent from the client; Prisma's 7→8 converter **rejects schemas that use PostGIS** [GEO-22, GEO-23]. Drizzle 0.45 (stable) has `geometry()` columns and GiST indexes; Kysely is SQL-first [GEO-24, GEO-25].
**Options:** (a) Prisma 7.10.1 pinned + raw SQL; (b) Prisma 8 RC; (c) **Drizzle 0.45 pinned + spatial SQL module**; (d) Kysely.
**Recommendation:** (c). Spatial queries stay in hand-written, parameterised SQL in one repository module regardless of the ORM, so the choice mostly affects migrations and relational queries. (a) is acceptable if the founder prefers Prisma, with the known cost of a later migration to Prisma 8. (b) is not acceptable for a demo day.
**Reversibility:** medium (migrations are SQL either way). **Reconsider when:** Prisma 8 reaches GA with stable PostGIS support.

### ADR-005 — AI provider for the MVP behind an abstraction

**Context:** keyframe analysis needs structured output, region hints good enough for anchoring, acceptable cost and latency, lawful data handling, availability in Türkiye. **Evidence:** Gemini is the only provider with a trained, documented box format (`box_2d`, 0–1000, spot-checked); Claude documents pixel-coordinate boxes and recommends against normalised coordinates; OpenAI states its models struggle with precise localisation; all three list Türkiye; Gemini's **free tier uses data to improve products**, the paid tier does not [AI-13, AI-14, AI-29, AI-04, AI-21, AI-34, AI-09]. Costs per analysis: Hydrogen ≈ $0.0099, 3.5 Flash-Lite ≈ $0.0028, Claude Haiku 5.5 ≈ $0.00065 ([03 §4.2](03-technical-feasibility.md#42-cost-per-keyframe-analysis)).
**Decision (recommended):** Gemini `gemini-4-hydrogen` on the paid Gemini Developer API (thinking low, project logging off) for the hackathon, A/B against `gemini-3.5-flash-lite` on day one; fallback adapter `claude-haiku-5-5`; fixture provider for tests and labelled offline replays. Pilot: Vertex AI `eu` endpoint with caching disabled, under a processing agreement and a KVKK transfer mechanism ([ADR-020](#adr-020--privacy-posture-for-the-hackathon-vs-public-launch)).
**Update 2026-11-27 (founder decision):** provider stays Gemini on the **paid Gemini Developer API (Google AI Studio key)**; the hackathon model is **`gemini-3.5-flash-lite`** instead of Hydrogen (`GEMINI_MODEL`; ≈ 3.6× cheaper per analysis). Reseller access (kie.ai) was considered and not chosen: an extra processor with unstated retention, undocumented structured output, and the founder had seen failures there. Hydrogen stays configurable; P02-T18 (A/B) becomes optional — box quality of Flash-Lite on campus frames is measured in P02-T17 instead.
**Consequences:** provider-specific adapters and box conversion; evaluation harness needed before any reliability claim. **Reversibility:** high (config switch). **Reconsider if:** the A/B or Phase 07 evaluation shows another model localises better, or legal review rules out a provider.

### ADR-006 — No single numeric accessibility score in the MVP

**Context:** a single score hides critical failures and unknowns and invites compliance misreadings. **Decision:** status + reasons + coverage ([08 §7–8](08-accessibility-engine.md#7-evaluation)); an internal preference-match metric only, never shown as an accessibility score. **Reversibility:** high. **Reconsider if:** institutions need an aggregate metric — then define it per [08 §8](08-accessibility-engine.md#8-coverage-and-the-optional-preference-match) with coverage always shown.

### ADR-007 — Keyframe analysis with keyframe-pose anchoring and tap-to-place

**Options:** per-frame cloud inference; on-device detector; user-triggered keyframes. **Evidence:** no licence-clean on-device detector covers our classes [03 §3](03-technical-feasibility.md#3-on-device-detection-models-and-datasets); ARKit supports arbitrary-ray raycasts and LiDAR depth [APL-08, APL-09]. **Decision:** analysis on tap; region hints projected from the stored keyframe pose; depth (LiDAR) or raycast (non-LiDAR); tap-to-place when evidence is insufficient ([09 §3](09-spatial-experience.md#3-live-ar-pipeline)). **Reversibility:** high. **Reconsider:** Phase 07 (throttled automatic mode, on-device model).

### ADR-008 — One node-graph model for tours; photo walkthrough first

**Decision:** tours → nodes → links + hotspots referencing observations; photo walkthrough is P0, 360° P1 when real spherical images exist, 3D in Phase 07; every tour labelled by type; links are never traversability evidence ([09 §6](09-spatial-experience.md#6-accessview-tours)). **Evidence:** no spherical capture API on iPhone; third-party spherical apps unverified; 360° cameras produce equirectangular JPEGs [PAN-02, PAN-04, PAN-12]. **Reversibility:** high.

### ADR-009 — iOS deployment target, toolchain and devices

**Evidence:** local Mac: macOS 26.5.1, Xcode 26.4; Xcode 27 needs macOS 26.6+; Apple does not support running from Xcode 26.x on iOS 27 devices; the team's iPhone 13 (no LiDAR) reported iOS 26.6 in June; iOS 27 supports iPhone 13 [APL-01, APL-02, APL-05, APL-07]. **Decision:** deployment target **iOS 18.0**; toolchain chosen to match the device: Xcode 26.4 if the phone is on iOS 26.x (freeze phone updates until after the demo), otherwise update the Mac to macOS 26.6.x and install Xcode 27.2 side by side; no iOS 27-only APIs in the hackathon; Tier B (non-LiDAR) is the primary demo tier unless a Pro iPhone is borrowed. **Update 2026-11-27 (founder):** three devices are available — iPhone 13 (iOS 26.6, no LiDAR, Tier B), iPhone 15 (no LiDAR, Tier B) and iPhone 18 Pro Max (LiDAR, Tier A); iOS versions of the 15 and the 18 Pro Max still to be read with `devicectl`. **Demo device preference: iPhone 18 Pro Max (Tier A), backup iPhone 13 (Tier B)**; every feature must still work on Tier B, LiDAR is detected at runtime. If the 18 Pro Max runs iOS 27.x, Xcode 26.4 cannot deploy to it: the path is macOS 26.6.x + Xcode 27.2 side by side — a founder decision, not taken yet. **Reconsider if:** all devices run iOS 26+ and a newer API becomes essential.

### ADR-010 — Media storage

**Evidence:** R2 $0.015/GB-month, free egress, 10 GB free; MinIO archived; LocalStack now needs a token [GEO-35–GEO-37]. **Decision:** `StorageService` interface; filesystem adapter locally; private Cloudflare R2 bucket when deployed; presigned PUT/GET; app uploads JPEG (sharp's prebuilt binaries cannot read HEIC [GEO-38]). **Reversibility:** high.

### ADR-011 — Map and place data strategy

**Evidence:** Apple permits storing Place IDs, not other MapKit data [APL-18, APL-19]; ODbL share-alike applies to merged derivative databases; OSM coverage of `wheelchair=*` in Türkiye is thin (~15,300 objects) [GEO-03, GEO-05, GEO-07]. **Decision:** MapKit renders the map and offers search; AccessLens places are app-owned with contributor-entered names and contributor-set coordinates; store only Apple Place IDs as references; optional campus OSM extract in a separate `osm` schema, referenced by ID, never merged into our observation tables, with visible attribution; OSM accessibility tags are **not** evidence in catalog v1. **Reconsider if:** we decide to publish an open ODbL layer (then design the derivative database deliberately) — and after legal review of the 2026 geodata permit regulation [GEO-17].

### ADR-012 — Synchronous analysis first, jobs later

**Decision:** synchronous `POST /scans/{id}/frames` with an 18 s provider deadline; response format already compatible with a future `202` + polling flow; BullMQ (PostgreSQL or Valkey backend) in Phase 06 [GEO-34]. **Reversibility:** high.

### ADR-013 — Guest sessions and invite-based contributors

**Decision:** guest sessions (JWT access + rotating hashed refresh tokens) can browse, evaluate and run private analyses within limits; publishing needs a contributor role granted by hashed, expiring invite codes; Sign in with Apple and account deletion in Phase 06 ([07 §3](07-api-and-ai-contracts.md#3-authentication-roles-and-limits)). **Reconsider:** before any public release.

### ADR-014 — Profiles stay on the device; stateless evaluation

**Evidence:** mobility needs are likely health data under KVKK (special category) and GDPR (Recital 35 names disability) [PRV-01, PRV-06, PRV-13]; App Store 5.1.3(ii) forbids personal health information in iCloud [PRV-31]. **Decision:** profiles in a local file excluded from backup; sent per evaluation request, never stored or logged by the server and **never sent to the AI provider**; server sync only with separate explicit consent (Phase 06). **Reversibility:** medium.

### ADR-015 — Schema-first contract: zod → OpenAPI 3.0.3 → Swift generator

**Evidence:** `@nestjs/swagger` emits OpenAPI 3.0.0; Swift OpenAPI Generator supports 3.0.3/3.1 and lacks `securitySchemes`; `nestjs-zod` does not support NestJS 12 [GEO-26–GEO-28]. **Decision:** zod schemas in `accesslens-backend/packages/contracts`, NestJS built-in validation, exported OpenAPI 3.0.3 committed, Swift client generated with auth middleware; fallback hand-written `Codable` types with contract tests. **Reversibility:** high.

### ADR-016 — Three-tab navigation for the hackathon

**Decision:** Explore · Lens · Me; tours under place detail; Contribute tab in Phase 06 ([04 §2](04-ux-and-design-system.md#2-information-architecture)). **Reversibility:** high.

### ADR-017 — English and Turkish from day one

**Decision:** String Catalogs with English development language and Turkish for all P0 strings; codes from the API; demo language follows the event. **Reversibility:** high. **Update 2026-11-27 (founder):** the app also has an in-app language choice (Me → Language: phone language / Türkçe / English), because demo phones may run in English; it sets the per-app `AppleLanguages` override (same as iOS Settings → Apps → AccessLens → Language) and applies at the next launch. See [04 §9](04-ux-and-design-system.md#9-localization).

### ADR-018 — Product and module names

**Evidence:** "AccessLens" collides with a CHI 2024 accessibility research system of the same name and with a live community accessibility map (accesslens.ca); "AccessMap" is an established UW Taskar Center product in the same domain; "AccessChain" and "AccessDNA" have unrelated prior uses [MKT-15, MKT-47, MKT-49, MKT-51]. No trademark databases were searched. **Options:** keep names for the hackathon and rename before any public launch; rename now; keep "AccessLens" but rename internal modules (e.g. "Map", "Tours"). **Recommendation:** keep the working names for the hackathon pitch while acknowledging the research system in Q&A; run TÜRKPATENT/EUIPO/USPTO/WIPO and App Store searches before any public release; drop "AccessMap" as a user-facing name now (use "Explore"). **Decision needed from the founder.**

### ADR-019 — Native RealityKit panorama viewer

**Evidence:** SceneKit deprecated in iOS 26; `RealityView` (iOS 18) supports a virtual camera; no maintained Swift viewer with hotspots; A15 textures up to 16,384 px [PAN-15–PAN-20]. **Decision:** RealityKit inside-out sphere + SwiftUI overlay hotspots; 4096 × 2048 default texture; gyro off by default and tested on iOS 27.2 [PAN-21]. **Reversibility:** high.

### ADR-020 — Privacy posture for the hackathon vs public launch

**Context:** KVKK requires a transfer mechanism for routine transfers abroad (standard contract notified to the Authority within 5 business days; explicit consent fits only occasional transfers); provider DPAs do not mention Türkiye; Principle Decision 2026/347 requires separate notice and consent texts [PRV-01–PRV-07, PRV-20–PRV-22]. **Decision:** **Hackathon:** only team members use the app; capture only at permitted locations with no identifiable people; profiles on device; consent screen naming the provider before the first upload; paid provider tier; short retention. **Public launch / pilot:** blocked until counsel confirms the controller, lawful bases, transfer mechanism (signed standard contract or an in-country/EU processing route), DPIA, notice texts and VERBİS status ([10 §10](10-security-privacy-and-trust.md#10-questions-for-legal-counsel)). **Reversibility:** n/a (governance).

### ADR-021 — Places are created at capture time, not entered by hand

**Context (2026-11-27):** Phase 01 seeded the pilot place from a hand-typed coordinate. The founder's product intent: the first person who scans a place defines it; everyone after sees it already there; nobody types coordinates per place. **Decision (accepted by the founder):** the Phase 02 "save to place" flow takes the phone's location at capture (`location_source = gps_capture`, with its accuracy) and offers **nearby AccessLens places** (viewport query around the fix, ~150 m) plus **"Add this place"**. Creating a place uses `POST /v1/places` ([07 §4.3](07-api-and-ai-contracts.md#43-places)): a contributor-entered name and category, the GPS fix (adjustable on a map when indoor accuracy is poor → `map_pin`), an optional Apple Place ID as `externalRef` — never stored MapKit names or other MapKit data ([ADR-011](#adr-011--map-and-place-data-strategy)) — and `409 possible_duplicate` candidates within 75 m. Floor and checkpoint are chosen or created by the contributor in the same flow (indoors GPS cannot tell floors or rooms). This moves place/checkpoint creation from P04-T09 into Phase 02 (new task P02-T19); the seeded T Blok stays as the demo's known place. **Clarifications recorded with the decision:** no model is trained per place — the multimodal model is used as-is and what accumulates per place is human-confirmed data; persistent AR anchors so a later visitor sees markers at the same physical spot (ARWorldMap relocalisation) stay in Phase 07 — the founder chose not to add them to the hackathon. **Reversibility:** high. **Reconsider if:** duplicate places become a moderation problem (Phase 06 merging).

## 3. Assumptions

| ID | Assumption | Basis | How to validate | Impact if wrong |
|---|---|---|---|---|
| AS-01 | The hackathon is one day and code starts at the event | Founder brief | Kickoff (A1, A11 in [13](13-hackathon-execution.md#1-assumptions-to-confirm-at-the-start)) | Schedule choice |
| AS-02 | Team of 2–4 with at least one iOS developer | Not stated | Kickoff | Scope cut |
| AS-03 | The iPhone 13 is the main demo device | Local inspection | Kickoff | Tier A paths untested |
| AS-04 | A university campus in Türkiye is the pilot setting | Founder brief | Permission request | Pilot plan |
| AS-05 | Judges value working, honest demos over feature counts | Common practice | Event rules | Pitch emphasis |
| AS-06 | People with mobility needs want pre-visit, personal, evidence-backed information | [01 §3](01-research.md#3-user-needs-evidence) | Co-design sessions | Product thesis |
| AS-07 | Contributors will capture at checkpoint level if the flow is fast | Hypothesis | Pilot metrics | Data coverage |
| AS-08 | Template defaults are reasonable starting points | Hypothesis | Co-design (Q-USR-01) | Engine defaults |

## 4. Open questions and validation backlog

| ID | Question | Owner | Needed by |
|---|---|---|---|
| Q-TEC-01 | Which iOS version is the iPhone 13 on now? Does the chosen Xcode deploy to it? | iOS lead | Before Phase 01 |
| Q-TEC-02 | Is there a paid Apple Developer Program membership (TestFlight, Sign in with Apple)? | Founder | Phase 06 (helpful earlier) |
| Q-TEC-03 | Can the team borrow a LiDAR iPhone? | Founder | Phase 02 |
| Q-TEC-04 | Does `CMMotionManager` prompt for permission on iOS 27.2? | iOS | Phase 04 (P1) |
| Q-TEC-05 | Is native Gaussian-splat rendering available in RealityKit on iOS 27.0, or "upcoming"? (sources conflict) | iOS | Phase 07 |
| Q-AI-01 | Do Gemini Hydrogen and 3.5 Flash-Lite differ in box quality on campus frames? | Backend | Phase 02 |
| Q-AI-02 | Provider DPA and KVKK standard contract — will a provider sign? | Founder + counsel | Before pilot |
| Q-DATA-01 | Is a 360° camera available? | Founder | Phase 04 |
| Q-DATA-02 | Written permission for entrance and interior capture at the pilot building | Founder | Phase 01 |
| Q-DATA-03 | Should imported OSM accessibility tags ever count as evidence? | Product | Phase 06 |
| Q-DATA-04 | Does the 2026 geodata permit regulation apply to crowdsourced accessibility data? | Counsel | Before pilot |
| Q-LEG-01 | Full list in [10 §10](10-security-privacy-and-trust.md#10-questions-for-legal-counsel) | Counsel | Before pilot |
| Q-USR-01 | Validate catalog labels, templates and status language with people with lived experience | Founder + design | Phase 06/08 |
| Q-USR-02 | Which information do stroller users and people with limited stamina need most? (evidence is thin) | Research | Phase 08 |
| Q-EVT-01 | Pitch length, language, judging criteria, live-demo setup | Founder | Kickoff |
| Q-NAME-01 | Final product name ([ADR-018](#adr-018--product-and-module-names)) | Founder | Before public release |
| Q-ENG-01 | Engine 1.0.0 choices where 08 was open (E1–E16 in [08 §14](08-accessibility-engine.md#14-implementation-notes--engine-100-catalog-202611-1-phase-03-2026-11-27)) — confirm or change; changes need a new engine/catalog version and fixtures | Founder + product | Phase 05 |
| Q-ENG-02 | Add `no_door` to `doorOperation` and `elevatorAbsent` to `place_survey` in the 07 §5.2 registry (engine already reads both) | Phase 02 owner + product | Phase 05 |

## 5. Blockers (genuinely blocking, as of 2026-11-27)

1. ~~Founder approval of the Phase 01 stack decisions~~ — accepted 2026-11-27; Phase 01 to be started from a new session.
2. ~~**Device/toolchain match** (Q-TEC-01)~~ — resolved 2026-11-27: the iPhone 13 runs iOS 26.6 and Xcode 26.4 deploys to it (ADR-009 path "Xcode 26.4 for iOS 26.x"; phone updates frozen until after the demo).
3. **AI provider paid account and key** (for live analysis; the fixture provider unblocks development meanwhile). As of 2026-11-27 the founder is re-checking whether Gemini is the right provider; ADR-005 stays Accepted until they decide otherwise.
5. ~~**Real pilot place data** for the Phase 01 seed~~ — resolved 2026-11-27: İAÜ Florya Kampüsü T Blok, floor -2, classroom 19 (GPS reading from the founder's phone).
6. **Development network filters tunnels** (found 2026-11-27): TLS to `*.trycloudflare.com` / `*.ngrok-free.dev` is reset by SNI on the Mac's network, so the tunnel tool is ngrok and the phone uses mobile data ([05 §6](05-system-architecture.md#6-local-development-and-demo-networking)). The founder's hosting choice (tunnel, not deploy) is unchanged.
4. ~~**Capture permission** at the pilot location (Q-DATA-02)~~ — closed by the founder on 2026-11-27; no further follow-up.
