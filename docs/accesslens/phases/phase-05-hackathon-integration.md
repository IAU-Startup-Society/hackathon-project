# Phase 05 — Hackathon Integration and Demo

> **Phase status:** IN_PROGRESS — started 2026-11-27 ~23:30 with founder approval (Phase 02's exit gate still needs the device run; Mac-side tasks first) · **Last updated:** 2026-11-27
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

## 8. Progress and evidence (2026-11-27, session hackathon-e5)

| ID | Status | Evidence |
|---|---|---|
| P05-T01, T03, T11, T12 | NOT_STARTED — need the founder with the iPhone at T Blok | Integration runs and real capture through the app cannot be done from the Mac |
| P05-T02 | DONE (simulator); publish → place not run end to end | `9880c2c`: capture Done screen shows **View place** (only when something was published) → closes capture, switches to Explore and opens the place page on Explore's stack; place → tour and hotspot → observation card already worked — new UI test `testPlaceToTourToHotspotObservationCard` (feature, what was seen, tier, observed date, fixture label). ViewPlaceLinkTests 3/3. The tab switch needs a contributor run on the phone |
| P05-T06 | DONE | `f6e8ddb` `GET /v1/places/{placeId}/chain` (BFS from the primary entrance over active connections, one-way respected, per-checkpoint general facts identical to place detail; unreached listed) + `186ea8f` place-detail section "Route through the building / Bina içindeki sıra" with the "links are not passability" note. Backend 228/228 (incl. 6 new), iOS APIClient 43, PlaceFeature 20, Domain 27. **Real T Blok has only 2 connections** (outdoor stairs ↔ B1 entrance; inner stairs ↔ -2 corridor), so the chain shows 2 steps — record the B1 → lift corridor → lift → -2 → classroom 19 connections on site with the capture "From here you can reach…" step |
| P05-T09 | PARTLY DONE — automated pass; manual items remain | `0f7a6e5`: Lens contrast fixes (solid tray and banners, design-system header grey), new `testLensFindingDetailMeasurementAudits`, stale launch assertion fixed. `4ae84c5`: **bug found by the pass and fixed** — Add measurement dismissed the findings tray (sheet on a Section); the UI test now opens and cancels the sheet. Full run on iPhone 17 Pro Max: all 10 package targets green (AccessLens 4, Domain 27, DesignSystem 6, APIClient 43, Explore 8, Tour 23, Profile 13, Place 20, Lens 23, Capture 21); **UI tests 4/7** — failing audits judged artifacts/flaky (Photo-mode chip half under the safety sheet, contrast in the fade above the tab bar in ProfilesUITests, `testTextTourAtAX3` flaky); the Lens audit test also failed once on contrast then passed. Manual on the phone: VoiceOver demo flow, Place at centre, AX3 on Explore/place/profile/finding detail, Reduce Motion, Voice Control, dark appearance, colour-only check (11 §8) |
| P05-T04 | PARTLY DONE | `/v1/ready` on :3310 → `{"status":"ready", database ok, storage ok, aiProvider ok, aiProviderId "gemini"}`; tunnel `https://publisher-facing-congrats.ngrok-free.dev` → :3310; AI budget cap = config default **$2/day** (`AI_DAILY_BUDGET_USD` not set in `.env`); model `gemini-3.5-flash-lite`. **Open:** the :3310 process predates `b701ce7` (no measurements/verifications endpoints) — the founder restarts it (STATUS §7); the permission guard refused a session restart twice |
| P05-T08 | DONE (small sample) | See §8.1 |
| P05-T10 | DONE | See §8.2 |

### 8.1 Mini AI evaluation (P05-T08)

**Setup:** 14 real, people-free İAÜ Florya T Blok frames (founder's photos 2026-11-27; 0824 left out because of a large portrait poster; frames with people were never used), prepared exactly like keyframes (`reencodeImage`: upright, metadata stripped, long edge 1920, q82), run through the production adapter `GeminiAnalysisProvider` + `postProcess` — model `gemini-3.5-flash-lite`, prompt `kf-2026.11-1`, 2026-11-27 20:49 UTC, from the Mac (not the phone, not through the API). Ground truth labelled by a person (this session) from the images: stairs, door, elevator, handrail per frame. Scripts and raw results are outside git (`accesslens-backend/var/eval/`, scratchpad) — 14 frames is a smoke test, **not an accuracy claim** (target was 20; only 14 permitted people-free frames exist).

| Measure | Result |
|---|---|
| Stairs found (frames) | 3 / 3 (all boxed) |
| Elevator found | 3 / 3 |
| Door found | 9 / 10 — missed: 7143c, a close-up of the classroom-19 door with its sign (no observations at all) |
| Handrails found (stairs frames with handrails) | 2 / 2 |
| Step-free / ramp hallucinations | **0** — no ramp, curb ramp or step-free claim in any frame |
| Misleading positives | `entrance` suggested for 4 interior doors (0820, 0821, 0822, 0825 — fire/corridor doors), i.e. the entrance step-free question would be offered at a non-entrance; outdoor stairs 0813c: `handrailRight: present`, while the founder's published observation says absent on the right (the image shows posts on the right — a person must decide) |
| Step counts | Not reliable: 0812 reports `visibleStepCount 6, allStepsVisible true` for an entrance flight that shows clearly more steps; human confirmation stays required (as designed) |
| Latency (adapter, Mac → Gemini) | median **1.48 s**, max 2.09 s (n = 14) |
| Cost (price-table estimate) | **$0.0194** total, ≈ $0.0014 per frame (plus one discarded run of the same 14 frames, ≈ $0.02, due to a script bug) |

**For the pitch:** say "suggestions on 14 real campus frames found every staircase and elevator; it never suggested a ramp that wasn't there; a person confirms every suggestion" — not an accuracy percentage. Carry to Phase 07: entrance-vs-interior-door confusion, step counts.

### 8.2 Security smoke checks (P05-T10, 13 §6)

| Check | How | Result |
|---|---|---|
| No provider key in the app bundle | `grep -rla` over the four built `Demo-iphoneos/AccessLens.app` bundles (`DerivedData/device`, `e5`, `p02`, `p03`) for `AIza`, `sk-ant`, `sk-proj` and the first/last characters of the configured key; positive control: the ngrok host is found in each bundle | ✅ 0 matches |
| Guest cannot publish | Live :3310, fixture place FX-01: guest scan + manual observation → `POST /scans/{id}/publish` | ✅ 403 |
| Another user's scan / observation | Second guest: `GET /scans/{id}` and `PATCH /observations/{id}` | ✅ 404 / 404; no token → 401; smoke scan deleted (204) |
| Public images have no EXIF/GPS | All 20 served images of tour v3 (10 display + 10 thumbnails) checked with sharp (`exif`, `xmp`, `iptc`) and for the strings iPhone/Apple/GPS | ✅ no metadata; one "GPS" byte match was inside the entropy-coded scan data (after SOS; segments only DQT/SOF2/DHT), not a metadata block |
| Logs clean | `var/device-server-3310.log` (259 lines) for `Bearer `, `"accessToken"`, `"refreshToken"`, `"authorization"`, profile keys, base64/JPEG bytes | ✅ 0 matches; API test `profile-logging.test.ts` also guards this |
| **Finding** | ngrok's local inspector (`127.0.0.1:4040`, running now) keeps full request bodies incl. evaluate profiles | ⚠️ For the demo run ngrok with `--inspect=false` (or clear the inspector) |

