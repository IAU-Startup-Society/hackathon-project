# Phase 03 — AccessMap + AccessDNA

> **Phase status:** IN_PROGRESS (started 2026-11-27 in parallel with 02 and 04 under [PARALLEL-WORK](../PARALLEL-WORK.md)) · **Last updated:** 2026-11-27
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

## 9. Evidence (2026-11-27)

### 9.1 Task status

| ID | Status | Evidence |
|---|---|---|
| P03-T01 | DONE | `packages/engine` 1.0.0 (catalog `2026.11-1`): `catalog.ts`, `resolve.ts`, `evaluate.ts`, `facts.ts`; commits `a9f873d` + `e52757a` (the first missed the untracked files) |
| P03-T02 | DONE | `pnpm --filter @accesslens/engine test` → **30/30**: 14 fixture cases of 08 §12.2–12.3 (A–E, FX-01-M ×2, -O, -C, -S, -B, FX-00 ×2, no-must-haves), FX-01-AI identical to FX-01 for A–E, the seven §12.4 invariants with fast-check (400 runs each; invariant 6 for single-source evidence — see [08 §14 E15](../08-accessibility-engine.md#14-implementation-notes--engine-100-catalog-202611-1-phase-03-2026-11-27)), general-facts tests. Fixtures in `packages/engine/fixtures/`, all `dataset: "fixture"` |
| P03-T03 | DONE | Migration `0007_p03_facts` (`7d48179`); `test/integration/facts-schema.test.ts` (CHECK lists = contract registries, unit/quantity, uniqueness, cascade). `PlaceFactsRepository` assembles `PlaceFacts` from published observations (Phase 02 `0004`) + measurements + verifications; FX-01 uses the labelled fixture facts while it has no published rows |
| P03-T04 | DONE | `GET /v1/catalog`, `POST /v1/suitability/evaluate`, `POST /v1/places/query`, `GET /v1/places/search`, place-detail facts/sources (`e52757a`, `0508c23` hasTour). `test/integration/suitability.test.ts`; **profile never logged**: `test/e2e/profile-logging.test.ts` starts the real API at `LOG_LEVEL=trace`, sends canary profiles (valid and invalid) and asserts no canary in stdout/stderr — a deliberate `stdout.write(body)` mutation made it fail, so the test bites |
| P03-T05 | DONE (simulator) | iOS `2b6c952`: Domain profile model/templates/store; DomainTests 27 + ProfileFeatureTests 13 pass on iPhone 17 simulator; backup exclusion asserted; **complete file protection still to be confirmed on a device** (the simulator may not report it) |
| P03-T06 | DONE | `328ed55`; ExploreFeatureTests 8, `ExplorePlaceUITests` (Explore → place → switch profile, accessibility audits) pass on the iPhone 17 simulator; **device 22:27**: map centred on campus, T Blok preview sheet shows status + lead reason + "9 gözlem" (screenshot IMG_7149) |
| P03-T07 | DONE | `328ed55`; PlaceFeatureTests 9; extra-sections slot carries Phase 04's tour; **device 22:27** (IMG_7150): "Olmazsa olmazlarınız doğrulanamıyor", "Rampa eğimi henüz ölçülmedi", "Bu girişi kullanın: -1. kat girişi (B1)", "Kanıtlar 8 ihtiyacınızdan 4 tanesini yanıtlıyor" — identical to the engine via the API; reasons with tier and date (IMG_7147/7148) |
| P03-T08 | DONE | Template picker, editor, Me list, `ProfileSwitcherChip`; `ProfilesUITests` with accessibility audits passes. Chip placement on Explore/detail comes with T06/T07 |
| P03-T09 | DONE | Every key extracted by the build exists in its module catalog with EN and TR (script comparing `.stringsdata` with the catalogs: 0 missing). Plus in-app language choice (`6cd6ea2`, ADR-017 update); the device showed the app in Turkish on an English phone |
| P03-T10 | DONE (API) | `ce25f18`: list with summary + cursor, put mine; reviews proven not to change results. iOS display with T07 |
| P03-T11 | DONE (simulator; live API tested; device pending) | Backend `b701ce7`: `POST /v1/observations/{id}/verifications` (contributors only; never own observation or own scan → 403; draft → 404; same verdict twice → 409; `resolved` obstructions only) maintains `verification_level` in the same transaction (confirm → `community_corroborated`, verifier/admin → `professionally_verified`); `test/integration/observation-facts.test.ts` also checks a dispute makes the fact `conflicting` and a verifier confirm gives tier 4 in place facts. iOS `e332086` + `f42047f`: "Still accurate" / "This is wrong" (dispute or no longer true, optional comment) under each fact for contributors (role from a fresh `GET /v1/me`), guests see a note, fixture facts get no buttons; reloads detail + personal result after a recorded verdict. PlaceFeatureTests 15/15, APIClientTests 41/41 (iPhone 17 Pro Max simulator). Not tried on the phone: the device server on :3310 must be restarted with the current tree first |

API suite on `accesslens_test_p03`: **219/219** (all sessions' committed tests).

### 9.2 Carry forward

- Catalog `2026.11-1`, engine `1.0.0`. Implementation choices E1–E16: [08 §14](../08-accessibility-engine.md#14-implementation-notes--engine-100-catalog-202611-1-phase-03-2026-11-27) (Q-ENG-01); registry additions `no_door`, `elevatorAbsent` (Q-ENG-02).
- FX-01 fixture facts are dated 2026-11-20/22: the elevator report leaves its 30-day window on **2026-12-22**, after which FX-01 shows R06 `EVIDENCE_STALE` (correct behaviour, not a bug).
- **Real data at T Blok (2026-11-27 21:40):** from the founder's photos (`~/Downloads/tur`, taken 21:18–21:23) Phase 03 listed only what is visible; the founder confirmed the list and answered the human-only questions (a step-free way in via the automatic-door entrance — via level/ramp not stated; the accessible elevator reaches -2 and was working). Published through the existing Phase 02/04 API as contributor `furkan-p03` (scan `01a21e50-980c-…`, `photo_only`, no media uploaded — classroom photos show identifiable people): 8 observations, no measurements. Result on the dev DB: manual wheelchair (80 cm) **CANNOT_CONFIRM** (R03 ramp/route unknown, R04 width not measured), walker **MEETS_MUST_HAVES**, stroller **MEETS_MUST_HAVES**, cane/crutches **NO_MUST_HAVES_SET** — switching profiles changes the real place's status as the engine specifies (API level; on the phone: pending the iOS screens).
- **Correction made:** the publishing script first created 5 checkpoints that duplicated the ones Phase 04's tour loader had made at 18:31; the 8 observations (Phase 03's own rows) were moved onto the existing checkpoints by SQL and the 5 duplicates set to `archived` (no other rows touched). The outdoor stairs observation (handrail one side) sits on "-1. kata inen dış merdiven", the "no step-free route" answer on "T Blok zemin girişi".
- To improve the real result: measure the B1 entrance door width and say whether the step-free way is level or a ramp (and its slope); confirm the -1 elevator corridor surface.

### 9.3 Exit gate (2026-11-27 22:30)

| Part | Result |
|---|---|
| Engine fixtures pass | ✅ 30/30 (all 08 §12 cases and invariants) |
| On the device a real place shows evidence with tiers and dates | ✅ iPhone 13 (iOS 26.6, Tier B), Demo build over the ngrok tunnel, mobile data: T Blok shows its 8 published observations with "Katkıda bulunan kişi doğruladı" and dates |
| Switching profiles changes its status with reasons matching the engine | ✅ on the real T Blok data through the API (manual wheelchair CANNOT_CONFIRM ↔ walker/stroller MEETS_MUST_HAVES); ✅ in the app on the simulator (`ExplorePlaceUITests`); the device card matches the engine for the active profile. **Open:** a device screenshot after switching to the walker profile |

**Finding:** the ngrok local inspector (`127.0.0.1:4040`) keeps full request bodies, so evaluate requests (profiles) are visible there on the demo Mac. The API itself never logs them (tested). For demos run `ngrok http 127.0.0.1:3310 --inspect=false` or clear the inspector — to add to 05 §6 / 10 when the founder agrees.

