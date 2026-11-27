# Phase 03 — AccessMap + AccessDNA

> **Phase status:** NOT_STARTED — requires founder approval · **Last updated:** 2026-11-27
> **Read first:** [12 Roadmap](../12-roadmap.md) → this file → [08 Accessibility engine](../08-accessibility-engine.md) · [04 UX §5.2–5.4, §6](../04-ux-and-design-system.md#52-needs-profile-editor-accessdna) · [07 API §4.2–4.4](../07-api-and-ai-contracts.md#42-catalog) · [06 Data model](../06-data-model.md) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

People can find real places on a native map, open a place and see the evidence (with tiers, dates and sources), and get a deterministic personal result that changes transparently when they switch or edit their needs profile. This delivers the planning value and the demo's "same entrance, different people" moment.

## 2. Scope

**In:** `accesslens-backend/packages/engine` with catalog v1, fact resolution, evaluation, coverage, fixtures and property tests; `GET /catalog`; `POST /suitability/evaluate`; `POST /places/query` with inline profile; place detail aggregation (facts by checkpoint, evidence, provenance); measurements and verifications tables (API for verification P1); Explore map with status pins, list, search; place detail screens; profile templates, editor, on-device storage (backup-excluded), switching; structured reviews (P1).

**Out:** graph chains (Phase 08), profile sync (Phase 06), filters beyond category (P1), in-app place creation (Phase 04).

## 3. Dependencies, assumptions, entry criteria

- **Depends on:** Phase 01 (places, checkpoints). Engine work starts immediately after contract freeze; screens need Phase 02 observations for real data (fixtures meanwhile).
- **Entry criteria:** ADR-006, 011, 014 approved.

## 4. Tasks

| ID | Task | Priority | Owner | Effort (h) | Depends on | Parallel |
|---|---|---|---|---|---|---|
| P03-T01 | Engine package: catalog v1, fact resolution (eligibility, tiers, conflicts, measurement intervals, freshness with `asOf`), scopes, best-entrance rule, overall status, coverage, reason codes | P0 | Backend | 2–3 | P01 | T05 |
| P03-T02 | Fixtures FX-01 and variants ([08 §12](../08-accessibility-engine.md#12-fixtures-and-expected-results)) as JSON + tests; property tests for the seven invariants | P0 | Backend | 1 | T01 | T05 |
| P03-T03 | Migrations: `measurements`, `verifications`, `reviews` (P1); repository that assembles `PlaceFacts` from published observations | P0 | Backend | 1 | P02-T01 | T01 |
| P03-T04 | `GET /catalog` (requirements, templates, feature registry, reference values with jurisdiction), `POST /suitability/evaluate`, `POST /places/query`, `GET /places/search`; profile bodies excluded from logs | P0 | Backend | 1 | T01, T03 | T06 |
| P03-T05 | iOS Domain: profile model, templates, editing rules, local store (Application Support, complete protection, `isExcludedFromBackup`), active profile | P0 | iOS | 1 | P01-T10 | T01 |
| P03-T06 | Explore: `Map` with annotations (glyph + colour + halo, 44 pt targets), selection preview sheet, Map/List switch, search, location permission flow (approximate OK; denied → campus default) | P0 | iOS | 1.5–2 | P01-T12 | T07 |
| P03-T07 | Place detail: header, personal result card with reasons and coverage, facts by checkpoint with tier/date/evidence thumbnails, sources and attribution, actions (Add info, Report — later) | P0 | iOS | 1.5–2 | T04 | T06 |
| P03-T08 | Profile editor and template picker; profile switcher chip on Explore and place detail; results refresh within 1 s on the demo dataset | P0 | iOS | 1–1.5 | T05 | T07 |
| P03-T09 | EN/TR strings for requirements, statuses, reason codes, templates | P0 | Design + iOS | 0.5–1 | T04 | — |
| P03-T10 | Structured reviews (API + UI), shown apart from facts | P1 | Backend + iOS | 1–1.5 | T03 | — |
| P03-T11 | Verification "Confirm still accurate" / "Dispute" (contributor) | P1 | Backend + iOS | 1 | T03 | — |

## 5. Expected behaviour and non-happy paths

- Statuses follow [08 §7.4](../08-accessibility-engine.md#74-overall-status-precedence); unknown and no-data states are visually distinct from barriers.
- No profile → `NO_MUST_HAVES_SET` with a prompt; place without evidence → `NO_DATA`.
- Offline → cached viewport and details with timestamps; profile editing works offline.
- Fixture places display "Demo fixture".

## 6. Tests and verification

- Engine: all fixtures, invariants, determinism, versioning.
- API: suitability contract tests; spatial query tests; profile never logged (log assertion test).
- iOS: profile store tests (backup exclusion flag set), status/copy mapping tests, XCUITest for Explore → place → switch profile, accessibility audit on Explore, place detail and editor.
- Device: switching between wheelchair, walker and cane profiles changes the real place's result as specified.

## 7. Definition of done and exit gate

**Exit gate:** engine fixtures pass; on the device, a real place shows evidence with tiers and dates, and switching profiles changes its status with reasons matching the engine output. Carry forward: catalog version, any template copy changes, known data gaps.

## 8. Risks

| Risk | Mitigation |
|---|---|
| Real data too sparse to show contrast | Capture the entrance carefully in Phase 02 (steps, handrails, ramp, door); show FX-01 only as a labelled fixture |
| Engine edge cases eat time | Implement scopes incrementally: entrance → facility → route |
| Map pin clutter | Limit to 200 per viewport; clustering later |
