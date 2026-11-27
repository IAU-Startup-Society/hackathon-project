# 12 — Roadmap

> **Status:** proposed (planning) · **Last updated:** 2026-11-27
> **Owns:** phase ordering (this file is the source of truth), dependencies, phase gates, the feature-to-phase matrix and roadmap-level risks.
> **Detail:** each phase has its own implementation file in [phases/](phases/). Time-boxed hackathon schedules are in [13 Hackathon execution](13-hackathon-execution.md). Current status is in [STATUS.md](STATUS.md).

---

## 1. Phases

| Phase | Focus | Result | When | Spec |
|---|---|---|---|---|
| 00 | Research and planning | This documentation set, evidence, decisions, roadmap | Done in the planning run (2026-11-27) | [phase-00](phases/phase-00-research-and-planning.md) |
| 01 | Foundation (walking skeleton) | Repo, API skeleton, PostGIS, contracts, seeded pilot place, iOS shell that lists places on a real iPhone over HTTPS | Hackathon hour 1 | [phase-01](phases/phase-01-foundation.md) |
| 02 | Live AR + AI vertical slice | Lens, keyframe analysis through the backend, suggestions, ≥ 1 real world-anchored marker, confirm/reject, photo mode, minimal publish to a seeded place | Hackathon track A + backend | [phase-02](phases/phase-02-live-ar-and-ai.md) |
| 03 | AccessMap + AccessDNA | Map/list/search, place detail with evidence, engine + fixtures, suitability API, profile editor and switching | Hackathon track B + backend | [phase-03](phases/phase-03-map-and-personalization.md) |
| 04 | AccessView + AccessCapture | One real venue photo walkthrough with hotspots and text tour; capture flow (create checkpoint, step-free question, measurements); 360° if assets exist | Hackathon track B/D + backend | [phase-04](phases/phase-04-tours-and-capture.md) |
| 05 | Hackathon integration and demo | Cross-feature flow, real campus data, accessibility/security checks, P1 stretch (report, chain, impact), deployment, rehearsals, fallbacks | Hackathon final hours | [phase-05](phases/phase-05-hackathon-integration.md) |
| 06 | Production-quality community data | Accounts, verification, staleness, moderation, media jobs and redaction, async analysis, offline drafts, report tracking, legal review, TestFlight | Weeks after the event | [phase-06](phases/phase-06-community-and-verification.md) |
| 07 | Advanced spatial intelligence | Evaluation dataset, on-device detection study, AR measurement validation, persistent anchors, RoomPlan/360°/3D | Weeks–months | [phase-07](phases/phase-07-advanced-spatial-intelligence.md) |
| 08 | Scale and institutional pilots | Graph-based AccessChain, institutions and dashboards, pilot operations, co-design, data partnerships | Months | [phase-08](phases/phase-08-scale-and-pilots.md) |

Change from the starting proposal: the minimal "save to a place and publish" step moved **into Phase 02**, and checkpoint tables moved **into Phase 01's seed**, because the hackathon's first priority is the complete chain camera → AI → anchor → save → map → personal result. Phase 04 keeps the richer capture features (creating checkpoints in the app, measurements, connections).

## 2. Dependencies and critical path

```mermaid
flowchart LR
  P00[00 Planning] --> P01[01 Walking skeleton<br/>+ contract freeze v0]
  P01 --> P02[02 Lens + AI + anchor<br/>+ minimal publish]
  P01 --> P03[03 Map + engine<br/>+ profiles]
  P01 --> P04[04 Tour + capture]
  P02 --> P05[05 Integration & demo]
  P03 --> P05
  P04 --> P05
  P05 --> P06[06 Community data]
  P06 --> P07[07 Spatial intelligence]
  P06 --> P08[08 Pilots]
  P07 -.->|persistent anchors,<br/>measurements| P08
```

**Hackathon critical path (P0):** Phase 01 skeleton on a real device → keyframe analysis end-to-end → one anchored marker → confirm → publish to the seeded real place → place detail shows the evidence → engine result changes with the profile. The tour (Phase 04) runs in parallel and joins at integration; if it slips, the demo still stands.

Parallel tracks during the event:

| Track | Phases | Typical owner |
|---|---|---|
| A — iOS spatial | 02 | iOS engineer comfortable with ARKit |
| B — iOS product | 03, 04 (viewer), 05 (polish) | iOS engineer |
| C — Backend and AI | 01, 02 (API), 03 (engine API), 04 (tour API) | TypeScript engineer |
| D — Data, content, pitch | 01 (permissions, seed), 04 (photos, measurements), 05 (rehearsal) | Product/design person |

## 3. Phase gates

| Phase | Entry gate | Exit gate (evidence required) |
|---|---|---|
| 01 | Founder approves Phase 01; kickoff assumptions confirmed ([13 §1](13-hackathon-execution.md#1-assumptions-to-confirm-at-the-start)) | The app on the team iPhone lists the seeded real place from the API over HTTPS; `openapi.json` exported; contract v0 frozen |
| 02 | 01 exit | On a physical iPhone at a real location: an analysis returns suggestions, ≥ 1 marker is anchored (automatically or by tap), and a confirmed observation is published to the seeded place |
| 03 | 01 exit (engine work can start immediately) | Engine fixtures pass; on the device, switching profiles changes a real place's status as the engine specifies |
| 04 | 01 exit; venue permission obtained | A real photo walkthrough (≥ 3 stops) with hotspots linked to published observations; text tour works with VoiceOver |
| 05 | 02 and 03 exits (04 optional) | Two consecutive clean runs of the demo flow on the demo device; fallbacks prepared and labelled; STATUS.md updated with measured values |
| 06 | Hackathon retrospective; founder decision to continue | Legal review items closed or accepted; moderation and verification in place; TestFlight build passes review checks |
| 07 | 06 exit; evaluation dataset protocol approved | Published evaluation reports for each spatial capability before it is enabled for users |
| 08 | 06 exit; institutional partner agreement; ethics approval where research is involved | Pilot KPIs defined and measured ([15](15-business-and-impact.md)) |

## 4. Feature-to-phase matrix

Cells describe the distinct increment delivered in that phase; empty means nothing changes.

| Capability | 01 | 02 | 03 | 04 | 05 | 06 | 07 | 08 |
|---|---|---|---|---|---|---|---|---|
| Live AR, tracking, safety | | Lens screen, coaching, consent, safety copy | | | Polish, device run | | Throttled auto-analysis mode | |
| Keyframe AI analysis | Contract + fixture provider | Real provider, validation, budgets | | | Mini evaluation (20 frames, if time) | Async jobs, evaluation loop | Full evaluation, model comparison | Cost at scale |
| World anchoring | | Keyframe-pose raycast/depth + tap-to-place | | | Protocol measurements | | Relocalisation, persistent anchors | |
| Photo mode | | Analysis on photos | | | | | | |
| Places and map | Seeded places, list endpoint | | Map, list, search, detail, add place | | | Merging, moderation | | Coverage dashboards |
| AccessDNA and engine | Catalog contract | | Engine, fixtures, editor, switching | | Regression run | Opt-in profile sync | | Graph chains |
| Capture and publish | Checkpoint tables + seed | Confirm/reject, publish to seeded checkpoint | | Create checkpoints, step-free question, measurements, connections | | Corroboration, staleness, flags | Validated AR measurement | Volunteer operations |
| AccessView tours | | | | Photo walkthrough (P0), 360° (P1), text tour | Hotspot polish | In-app authoring, CDN | 3D twin pilot | Multi-venue tours |
| AccessChain | Tables | | Per-checkpoint results | Connections | Linear chain view (P1) | | | Alternative paths |
| Reviews | | | Structured reviews (P1) | | | Moderation | | |
| AccessReport | | | | | Create + share (P1) | Status tracking, before/after evidence | | Institution workflows |
| AccessImpact | | | | | Activity counts (P1) | Outcome metrics | | Pilot reporting |
| Security and privacy | Auth, config validation, secrets | Upload hygiene, consent | Authorization matrix tests | Presigned media pipeline | Pre-demo security check | Redaction jobs, deletion, legal review, DPIA | | DPA, institutional agreements |
| Accessibility of the app | Design tokens, components | Findings tray, announcements | List alternatives, labels | Text tour | Full manual audit | Increased-contrast review | | User testing rounds |

## 5. Scope lines for the event

P0, P1 and P2 for the hackathon are defined in [13 §3](13-hackathon-execution.md#3-scope-p0-p1-p2-and-cut-order). In short: P0 is the critical path above plus a three-stop photo walkthrough; P1 is 360°, reports, chain view, impact counts, measurements and reviews; everything else is P2 and belongs to Phases 06–08.

## 6. Roadmap risks

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| R1 | The installed Xcode (26.4) cannot deploy to the team iPhone's iOS version, and Xcode 27 needs a newer macOS than the Mac has (26.5.1) | Unknown until checked | Blocks all device work | First 15 minutes: check the iPhone's iOS version and run a blank app on it; see [ADR-009](17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices) |
| R2 | The only confirmed device has no LiDAR | Known | Weaker automatic placement | Raycast against estimated planes, tap-to-place fallback; borrow a Pro iPhone if possible |
| R3 | AI provider key/billing not ready | Medium | No live analysis | Get the key in the first hour; fixture provider and manual entry as labelled fallback |
| R4 | No permission to capture inside a campus building | Medium | No interior tour | Ask early; fall back to a public outdoor entrance and the team's own permitted space |
| R5 | Venue network unreliable | Medium | Analysis fails live | Deployed API + phone hotspot; recorded, labelled real result as last resort |
| R6 | No 360° camera | High | No true panorama | Photo walkthrough (P0) is designed to stand alone |
| R7 | Time overrun | High | Unfinished demo | Strict cut order ([13 §3](13-hackathon-execution.md#3-scope-p0-p1-p2-and-cut-order)); integration checkpoint at mid-day |
| R8 | Swift 6 concurrency friction with ARKit delegates | Medium | Slower AR work | Isolate AR in `SpatialKit`; allow Swift 5 mode there |
| R9 | Model localisation too poor for automatic anchoring | Medium | Mostly tap-to-place | Honest UI; tap-to-place is first-class; measured in Phase 07 |
| R10 | Overclaiming in the pitch | Medium | Credibility | Claims checklist in [14 §6](14-pitch-and-demo.md#6-claims-checklist) |
