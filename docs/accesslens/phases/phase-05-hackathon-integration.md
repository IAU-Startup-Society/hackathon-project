# Phase 05 — Hackathon Integration and Demo

> **Phase status:** NOT_STARTED — requires founder approval · **Last updated:** 2026-11-27
> **Read first:** [13 Hackathon execution](../13-hackathon-execution.md) → this file → [14 Pitch & demo](../14-pitch-and-demo.md) · [11 Testing §4, §8](../11-testing-and-evaluation.md#4-end-to-end-scenario-capture-to-discovery) · [10 Security §11](../10-security-privacy-and-trust.md#11-security-controls-checklist) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

Join the tracks into one honest, rehearsed demo: real capture at a permitted location → AI suggestions → anchored marker → confirmation → publication → map → personal results for different profiles → interior walkthrough hotspot; plus P1 stretch items where time allows. Prepare labelled fallbacks and the pitch.

## 2. Scope

**In:** cross-feature links (publish → "View on map"; place → tour; hotspot → observation), real campus data seeding through the app, deployment and budget cap, accessibility pass, security smoke checks, two clean end-to-end runs, backup recording, pitch and rehearsals. **P1 (in value order):** 360° viewer (Phase 04 T08), improvement report + share, linear chain view, impact counts, mini AI evaluation (20 frames), on-device face blur.

**Out:** everything in Phases 06–08.

## 3. Dependencies, entry criteria

Phases 02 and 03 exit gates passed (Phase 04 optional but expected). Feature freeze time agreed at kickoff.

## 4. Tasks

| ID | Task | Priority | Owner | Effort (h) | Depends on | Parallel |
|---|---|---|---|---|---|---|
| P05-T01 | Integration run 1 ([11 §4](../11-testing-and-evaluation.md#4-end-to-end-scenario-capture-to-discovery)); list and prioritise blockers | P0 | Lead | 0.5 | P02, P03 | — |
| P05-T02 | Cross-links: publish success → place detail; place → tour; hotspot → observation card | P0 | iOS | 0.5–1 | T01 | T03 |
| P05-T03 | Real data: capture the demo entrance(s) and tour hotspot observations through the app; verify tiers, dates, photos | P0 | Data | 1 | P02 | T02 |
| P05-T04 | Deploy (or tunnel), set budget cap, invite codes, Demo build badge; `/v1/ready` green | P0 | Backend | 0.5 | P01-T13 | T02 |
| P05-T05 | Improvement report: `POST /reports`, template texts, mitigation library, on-device PDF/text share with the fixed footer | P1 | Backend + iOS | 1.5–2 | P02 | T06 |
| P05-T06 | Linear chain view (BFS over connections) on place detail | P1 | Backend + iOS | 1–1.5 | P04-T11 | T05 |
| P05-T07 | Impact counts from deduplicated `impact_events` (definitions shown) | P1 | Backend + iOS | 1 | P02 | — |
| P05-T08 | Mini AI evaluation: 20 labelled permitted frames, report recall for barrier features, misleading positives, latency, cost — or record "not evaluated" | P1 | Backend + Data | 1 | P02 | — |
| P05-T09 | Accessibility pass ([11 §8](../11-testing-and-evaluation.md#8-manual-accessibility-checklist-run-before-the-demo)) and fixes | P0 | iOS + Design | 0.75 | T02 | T10 |
| P05-T10 | Security smoke checks ([13 §6](../13-hackathon-execution.md#6-demo-readiness-checklist)): no keys in the bundle, guest cannot publish, other users' scans 404, no metadata in public images, logs clean | P0 | Backend | 0.5 | T04 | T09 |
| P05-T11 | Feature freeze; integration run 2 and 3 (two consecutive clean runs) | P0 | Lead | 0.5 | all P0 | — |
| P05-T12 | Backup recording of a real run, labelled with date and time; fixture replay of a real earlier analysis prepared and labelled | P0 | Data | 0.5 | T11 | — |
| P05-T13 | Pitch deck/script and rehearsal ×2 with the claims checklist ([14 §6](../14-pitch-and-demo.md#6-claims-checklist)) | P0 | Founder | 1 | T11 | — |
| P05-T14 | STATUS update: what was verified on the device, measured latency/placement numbers, what remains unverified | P0 | Lead | 0.25 | T11 | — |

## 5. Expected behaviour

Everything shown is real or visibly labelled (recorded result, fixture, added manually, placed by tap). No pitch claim exceeds what STATUS records.

## 6. Definition of done and exit gate

**Exit gate:** two consecutive clean runs on the demo device; fallbacks ready and labelled; accessibility and security checklists complete; STATUS updated. Carry forward to Phase 06: list of shortcuts taken, bugs, user and judge feedback, measured numbers.

## 7. Risks

| Risk | Mitigation |
|---|---|
| Late integration surprises | Integration run 1 by mid-day |
| Stage network | Phone hotspot; labelled replay |
| Overclaiming under pressure | Claims checklist reviewed by a second person |
