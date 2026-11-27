# Phase 06 — Production-Quality Community Data

> **Phase status:** NOT_STARTED · **Last updated:** 2026-11-27
> **Read first:** [README](../README.md) → [12 Roadmap](../12-roadmap.md) → this file → [06 Data model](../06-data-model.md) · [07 API](../07-api-and-ai-contracts.md) · [08 Engine](../08-accessibility-engine.md) · [10 Security & trust](../10-security-privacy-and-trust.md) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

Turn the hackathon prototype into a service that strangers can trust and safely contribute to: real accounts, verification and corroboration, stale-data handling, moderation, a privacy-preserving media pipeline, offline-tolerant capture, report tracking, and the legal and App Store groundwork for a TestFlight pilot.

**User value:** people planning visits see evidence that is corroborated, current and moderated; contributors can work with poor connectivity and see their work verified; coordinators can follow a barrier report through to a verified fix.

## 2. Scope

**In scope:** Sign in with Apple and in-app account deletion; verification UX and tier display; revalidation of stale facts; flags, moderation queue and audit log; media jobs (thumbnails, server-side redaction, metadata verification) on a job queue; asynchronous analysis; offline drafts; report status tracking with before/after evidence; opt-in profile sync; in-app tour authoring; the Contribute tab; CI; backups; legal review; TestFlight readiness; the first co-design round.

**Out of scope:** on-device detection models, AR measurement, persistent anchors and 3D (Phase 07); institution dashboards and graph-based chains (Phase 08); Android and web clients (decide after Phase 08 evidence).

## 3. Dependencies, assumptions, entry criteria

- **Depends on:** Phase 05 exit (the demo flow works end-to-end); [17](../17-decisions-and-open-questions.md) decisions still valid or updated.
- **Assumptions:** the founder decides to continue after the event; at least one iOS and one backend engineer for several weeks; qualified legal counsel is available for KVKK/GDPR review; an Apple Developer Program membership exists (needed for Sign in with Apple and TestFlight).
- **Entry criteria:** hackathon retrospective written; STATUS.md lists every known shortcut taken during the event; repository under version control with CI possible.

## 4. Deliverables and task checklist

Effort ranges are rough estimates in engineer-days. All tasks start `NOT_STARTED`.

| ID | Task | Priority | Owner role | Effort | Depends on | Parallel with |
|---|---|---|---|---|---|---|
| P06-T01 | Retrospective: list hackathon shortcuts, bugs, user feedback, measured metrics; update STATUS and decisions | P0 | Founder + team | 0.5 | — | — |
| P06-T02 | CI: lint, unit/integration tests, contract check, iOS build and tests on every change | P0 | Backend + iOS | 1–2 | T01 | T03–T05 |
| P06-T03 | Legal review: data inventory, lawful bases, explicit-consent texts, cross-border transfer mechanism for AI processing, DPIA, privacy notice, retention schedule ([10 §10](../10-security-privacy-and-trust.md#10-questions-for-legal-counsel)) | P0 | Founder + counsel | External | T01 | All |
| P06-T04 | Sign in with Apple; guest → account upgrade; in-app account deletion; token lifecycle hardening | P0 | iOS + backend | 3–4 | T02 | T05–T07 |
| P06-T05 | Verification UX: confirm/dispute/outdated on observations, tier badges, independence rules (no self-verification, not same scan), conflict display | P0 | iOS + backend | 3 | T04 | T06 |
| P06-T06 | Staleness and revalidation: "still accurate?" prompts on stale facts, contributor task list for stale/unknown items | P1 | iOS + backend | 2 | T05 | T07 |
| P06-T07 | Flags, moderation queue, actions (hide, restore, warn), audit log; minimal internal moderation console (web or CLI) with role checks | P0 | Backend (+ small web UI) | 4–6 | T04 | T08 |
| P06-T08 | Job queue (BullMQ on a Redis-compatible store, licence checked — see [03 §5](../03-technical-feasibility.md#5-backend-data-and-infrastructure)) for media processing, retention purges and async analysis | P0 | Backend | 2–3 | T02 | T07 |
| P06-T09 | Server-side redaction job: face and licence-plate detection with a licence-compatible model; redaction state transitions; manual review queue for failures; restroom-media rule | P0 | Backend (ML) | 4–6 | T08 | T10 |
| P06-T10 | Asynchronous analysis (`202` + polling or push), retries, dead-letter handling; app switches by response code | P1 | Backend + iOS | 2–3 | T08 | T09 |
| P06-T11 | Offline drafts on iOS: store captures and confirmations locally, sync with idempotency keys, conflict handling | P1 | iOS | 4–5 | T04 | T12 |
| P06-T12 | Report status tracking: status events, before/after evidence, resolution requires verification; impact "barrier resolved (verified)" | P1 | Backend + iOS | 3 | T05 | T11 |
| P06-T13 | Opt-in profile sync: explicit consent screen, encryption at rest, export and delete | P2 | Backend + iOS | 2 | T03, T04 | — |
| P06-T14 | In-app tour authoring: create nodes from photos/360° images, place links and hotspots, preview, publish checks | P1 | iOS | 5–7 | T08 | T11 |
| P06-T15 | Contribute tab: my drafts, tasks (stale/unknown items near me), reports; contributor guidelines and short training | P1 | iOS + design | 3 | T05, T06 | — |
| P06-T16 | Abuse prevention: per-account limits on publications, burst detection, new-account restrictions, reputation signals for tiering | P1 | Backend | 2–3 | T07 | — |
| P06-T17 | Observability: error tracking (privacy-reviewed vendor or self-hosted), metrics, budget alerts | P1 | Backend | 2 | T02 | — |
| P06-T18 | Database backups, point-in-time recovery, restore drill; retention purge verification | P0 | Backend | 1–2 | T08 | — |
| P06-T19 | CDN for public media; cache headers; signed URL policy review | P2 | Backend | 1 | T09 | — |
| P06-T20 | App Store readiness: privacy manifest, privacy nutrition labels, Accessibility Nutrition Labels (truthful), review-guideline checklist incl. third-party AI disclosure, TestFlight build | P0 | iOS + founder | 2–3 | T03, T04 | — |
| P06-T21 | Accessibility: increased-contrast palette review; full VoiceOver audit; first co-design and usability round with people with mobility needs (consented, compensated) | P0 | Design + founder | 3–5 + sessions | T01 | All |

## 5. Data, API and migration changes

- **New tables:** `accessibility_profiles` (opt-in), `moderation_flags`, `report_status_events`, `audit_log`, `place_fact_cache` ([06 §4.10](../06-data-model.md#410-later-tables-outline)).
- **Changed:** `users.auth_provider` gains `apple`; `media_assets.redaction_status` transitions driven by jobs.
- **API:** `POST /v1/auth/apple`, `DELETE /v1/me` (now real), `POST /v1/flags`, moderation endpoints under `/v1/admin/*` (moderator role), `GET /v1/analyses/{id}`, `PATCH /v1/reports/{id}/status`, `GET/PUT /v1/me/profiles` (opt-in).
- **Compatibility:** all changes additive within `v1`; the synchronous analysis path keeps working for older app builds until they are retired.
- **Migration of hackathon data:** review every published observation and image from the event; re-run redaction; mark team-seeded data with its true provenance; delete anything captured without clear permission.

## 6. Implementation notes and expected behaviour

- **Verification independence:** a confirmation counts toward tier 3 only if the verifier is a different account that did not take part in the scan; disputes create conflicts per [08 §6.4](../08-accessibility-engine.md#64-conflicts).
- **Moderation:** hidden content disappears from public endpoints immediately and from caches within minutes; the author is notified with a reason; every action is in the audit log.
- **Redaction failures** keep media private and send them to manual review; nothing is published while redaction is pending.
- **Offline:** drafts are private until synced; publishing requires connectivity and re-checks every precondition on the server.
- **Fallbacks:** if the job queue is down, uploads remain private and are processed later; analysis can fall back to the synchronous path.

## 7. Tests and acceptance

- Authorization matrix extended to moderator and admin endpoints.
- Redaction pipeline tested with consented test images; measured detection rates reported (no claim of complete redaction).
- Offline drafts: airplane-mode capture, later sync, duplicate-free.
- Account deletion: personal data removed, contributions anonymised, tokens revoked; verified by a test that inspects the database.
- TestFlight build passes an internal review checklist; accessibility audit has no open P0 issues.

## 8. Definition of done and exit gate

**Done when:** every P0 task is complete with evidence in STATUS.md; legal review items are closed or explicitly accepted by the founder; a TestFlight build is available to pilot participants; moderation and verification are live; backups have been restored at least once in a drill.

**Exit gate to Phases 07/08:** the above, plus a written go/no-go for the campus pilot.

## 9. Risks

| Risk | Mitigation |
|---|---|
| Legal review finds that health-related profile data or cross-border AI processing needs changes | Profiles already stay on the device; provider choice behind an adapter; regional processing options re-evaluated |
| Redaction models miss faces | Contributor attestation, restroom rule, manual review of flagged media, report detection rates honestly |
| Moderation load exceeds volunteer capacity | Rate limits for new accounts; prioritised queue; pilot-limited scope |
| Scope creep | Keep P1/P2 tasks movable; the exit gate is about trust, not features |

## 10. Carry into the next phases

Evaluation dataset protocol and consent (for Phase 07), moderation metrics and contributor feedback (for Phase 08 pilot design), any changed decisions recorded in [17](../17-decisions-and-open-questions.md).
