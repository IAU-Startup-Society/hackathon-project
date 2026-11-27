# AccessLens — Documentation

> **See the world differently.** A native iOS app and independent backend that turn camera-captured, human-confirmed accessibility evidence into personal results — in AR on site, on a map before leaving, and inside venues through walkthroughs.
> **Status (2026-11-27):** Phase 00 complete; Phase 01 (walking skeleton) **DONE** — the iPhone lists the real pilot place from the API over HTTPS. Phases 02–04 await founder approval. Live status: [STATUS.md](STATUS.md).

## Reading order

| If you are… | Read |
|---|---|
| A teammate or judge | [00 Executive summary](00-executive-summary.md) → [14 Pitch & demo](14-pitch-and-demo.md) |
| The founder reviewing the plan | [00](00-executive-summary.md) → [17 Decisions](17-decisions-and-open-questions.md) → [12 Roadmap](12-roadmap.md) → [13 Hackathon execution](13-hackathon-execution.md) → [STATUS](STATUS.md) |
| An implementation session (human or Claude Code) | This README → [STATUS](STATUS.md) → [12 Roadmap](12-roadmap.md) → the current phase file in [phases/](phases/) → the domain specs it links → [17 Decisions](17-decisions-and-open-questions.md) |

## Documents

| # | Document | Owns |
|---|---|---|
| 00 | [Executive summary](00-executive-summary.md) | Problem, thesis, SDG traceability, MVP |
| 01 | [Research](01-research.md) | Competitors, user evidence, SDG/statistics, standards and law, open data, pilot context, differentiation |
| 02 | [Product requirements](02-product-requirements.md) | Personas, use cases, functional and non-functional requirements |
| 03 | [Technical feasibility](03-technical-feasibility.md) | Platform, AI, backend, panorama/3D, maps evidence; feasibility table |
| 04 | [UX & design system](04-ux-and-design-system.md) | IA, flows, screens and states, tokens, app accessibility, copy, localization |
| 05 | [System architecture](05-system-architecture.md) | iOS and backend modules, infrastructure, repo layout, trade-offs |
| 06 | [Data model](06-data-model.md) | Schema, constraints, coordinate systems, provenance, lifecycles, retention |
| 07 | [API & AI contracts](07-api-and-ai-contracts.md) | Endpoints, auth, errors, keyframe-analysis contract |
| 08 | [Accessibility engine](08-accessibility-engine.md) | Requirement catalog, templates, deterministic evaluation, fixtures |
| 09 | [Spatial experience](09-spatial-experience.md) | AR anchoring, device tiers, photo mode, tours, 3D path |
| 10 | [Security, privacy & trust](10-security-privacy-and-trust.md) | Legal context, threats, data inventory, consent, redaction, safety, App Store |
| 11 | [Testing & evaluation](11-testing-and-evaluation.md) | Test matrix, device protocol, AI evaluation, targets |
| 12 | [Roadmap](12-roadmap.md) | **Source of truth for phase order**, gates, feature-to-phase matrix |
| 13 | [Hackathon execution](13-hackathon-execution.md) | Kickoff checks, P0/P1/P2, 4/6/8-hour plans, fallbacks |
| 14 | [Pitch & demo](14-pitch-and-demo.md) | Script, demo sequence, backups, claims checklist |
| 15 | [Business & impact](15-business-and-impact.md) | Hypotheses, participatory design, pilot, impact metrics |
| 16 | [Cost & operations](16-cost-and-operations.md) | Costs, deployment options, controls, scaling |
| 17 | [Decisions & open questions](17-decisions-and-open-questions.md) | ADRs, assumptions, blockers, backlog |
| 18 | [Source register](18-source-register.md) | Every external source with claims and limitations |
| — | [STATUS](STATUS.md) | Current phase, verified facts, next approved action |
| — | [PARALLEL-WORK](PARALLEL-WORK.md) | Rules for running Phases 02–04 in parallel sessions on one checkout |

Phase files: [00](phases/phase-00-research-and-planning.md) · [01](phases/phase-01-foundation.md) · [02](phases/phase-02-live-ar-and-ai.md) · [03](phases/phase-03-map-and-personalization.md) · [04](phases/phase-04-tours-and-capture.md) · [05](phases/phase-05-hackathon-integration.md) · [06](phases/phase-06-community-and-verification.md) · [07](phases/phase-07-advanced-spatial-intelligence.md) · [08](phases/phase-08-scale-and-pilots.md)

## Key decisions (all awaiting founder approval — see [17](17-decisions-and-open-questions.md))

- Native iOS (Swift/SwiftUI, ARKit, RealityKit, MapKit), **iOS 18.0** minimum; TypeScript **NestJS 12** monolith on Node 26; **PostgreSQL 18 + PostGIS 3.7**; **Drizzle** (not Prisma, because npm's current Prisma is the 8.x release candidate and its migration path rejects PostGIS schemas); Cloudflare R2; OpenAPI 3.0.3 + Swift OpenAPI Generator.
- AI: **Gemini** (`gemini-4-hydrogen`, A/B vs `gemini-3.5-flash-lite`) behind an adapter, fallback Claude Haiku 5.5; the model reports visible features only, never measurements; everything is a suggestion until a person confirms it.
- Personal results are deterministic (catalog v1, 14 requirements; status + reasons + coverage; no single score); profiles stay on the device.
- Tours: photo walkthrough first, 360° when real spherical images exist; links are never traversability evidence.

## Rules for implementation sessions

1. Do only approved phases; tasks start `NOT_STARTED`; mark DONE only with evidence recorded in [STATUS.md](STATUS.md).
2. When a decision changes, update the ADR in [17](17-decisions-and-open-questions.md) **and** the owning document.
3. Never present fixtures, recordings or AI suggestions as real or verified; never add measurement or compliance claims.
4. Do not touch the existing PostgreSQL on port 5432 of the development Mac; never commit secrets.
