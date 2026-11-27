# Phase 02 — Live AR + AI Vertical Slice

> **Phase status:** IN_PROGRESS (started 2026-11-27 under [PARALLEL-WORK](../PARALLEL-WORK.md)) · **Last updated:** 2026-11-27
> **Read first:** [12 Roadmap](../12-roadmap.md) → this file → [09 Spatial experience](../09-spatial-experience.md) · [07 API & AI §4.6–§5](../07-api-and-ai-contracts.md#46-scans-and-keyframe-analysis) · [04 UX §5.5–5.7](../04-ux-and-design-system.md#55-lens-live-ar) · [10 Security & trust](../10-security-privacy-and-trust.md) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

On a real iPhone at a real, permitted location: open Lens, analyse a keyframe through the backend, see structured suggestions, get **at least one real world-anchored marker** (automatic when evidence supports it, otherwise tap-to-place), confirm or correct the suggestion, and publish it to a seeded real place and checkpoint. This is the heart of the demo and the contributor workflow.

## 2. Scope

**In:** Lens screen (ARView host, coaching, tracking chip, safety and cloud-analysis consent), keyframe capture, upload, synchronous analysis endpoint with the recommended provider adapter, validation and post-processing, budgets and rate limits, findings tray and finding detail, region-hint → world-anchor resolver, tap-to-place and Place at centre, marker rendering with SwiftUI labels, confirm/correct/reject, minimal save-to-place (choose seeded place + checkpoint, answer the step-free question) and publish (contributor), photo mode, diagnostic anchor records.

**Out:** automatic periodic analysis, on-device detection, AR measurement, persistence across sessions (Phase 07); creating places/checkpoints in the app, measurements UI (Phase 04).

## 3. Dependencies, assumptions, entry criteria

- **Depends on:** Phase 01 exit (device, HTTPS, contract v0, seeded place and checkpoints, fixture provider).
- **Entry criteria:** ADR-005, 007, 010, 012, 020 approved; paid AI provider key in the server environment with a budget cap (until then, use the fixture provider and label it).
- **Assumptions:** iPhone 13 (Tier B) is the primary device; a LiDAR device is optional.

## 4. Tasks

| ID | Task | Priority | Owner | Effort (h) | Depends on | Parallel |
|---|---|---|---|---|---|---|
| P02-T01 | Migrations: `scans`, `media_assets`, `scan_frames`, `ai_analyses`, `observations` (with trust constraints), `spatial_anchors` | P0 | Backend | 0.5 | P01 | T02 |
| P02-T02 | `POST /scans`, `POST /scans/{id}/frames` (multipart, idempotent by `clientFrameId`), sniffing, size/pixel limits, sharp re-encode (autoOrient, metadata stripped), private storage via `StorageService` (filesystem adapter) | P0 | Backend | 1–1.5 | T01 | T03 |
| P02-T03 | Provider adapters: Gemini (`box_2d` → canonical box), fixture; Claude Haiku adapter (P1 fallback); versioned prompt file `kf-2026.11-1`; deadline 18 s; one retry | P0 | Backend | 1–1.5 | P01-T05 | T02 |
| P02-T04 | Validation and post-rules ([07 §5.5](../07-api-and-ai-contracts.md#55-validation-and-post-processing-server)); `notSeenInFrame`; persistence of suggestions (private) | P0 | Backend | 0.5–1 | T02, T03 | — |
| P02-T05 | Budget cap, per-user/day and per-minute limits, one concurrent analysis | P0 | Backend | 0.5 | T02 | T04 |
| P02-T06 | `PATCH /observations/{id}` (confirm/correct/reject); `POST /scans/{id}/publish` with attestations; contributor role checks; `GET /scans/{id}` | P0 | Backend | 1 | T04 | T07 |
| P02-T07 | Lens screen: ARView in SwiftUI, world tracking (planes; depth/mesh when supported), coaching overlay, tracking chip, session epoch, motion-speed warning | P0 | iOS spatial | 1–1.5 | P01-T10 | T02 |
| P02-T08 | Consent sheet (names the provider; separate from the information notice) and first-use safety card; manual mode when declined | P0 | iOS | 0.5 | T07 | T09 |
| P02-T09 | Keyframe capture actor: copy pose, intrinsics, resolution, depth (Tier A); orient, downscale ≤ 1536 px, JPEG without metadata; never retain `ARFrame` | P0 | iOS spatial | 1 | T07 | T08 |
| P02-T10 | Region → sensor pixel → keyframe ray maths in `SpatialKit` with unit tests (four orientations, scaled uploads) | P0 | iOS spatial | 1 | — | T07 |
| P02-T11 | Anchor resolver: depth sampling (Tier A) / `ARRaycastQuery` from keyframe pose (Tier B), aggregation and validation, `ARAnchor` + marker entity; staleness rules | P0 | iOS spatial | 1–1.5 | T09, T10 | T12 |
| P02-T12 | Findings tray and finding detail (evidence photo with region, attribute controls, Confirm / Not this / Save), VoiceOver announcements | P0 | iOS | 1–1.5 | T06 | T11 |
| P02-T13 | Tap-to-place and "Place at centre"; record placement method via `POST /observations/{id}/anchors` | P0 | iOS spatial | 0.5 | T11 | — |
| P02-T14 | SwiftUI marker labels positioned by projection (~30 Hz), hidden when behind the camera; personal relevance hints (P1, needs Phase 03 profile) | P0 (labels) / P1 (hints) | iOS | 0.5–1 | T11 | — |
| P02-T15 | Save to place (minimal): choose seeded place + existing checkpoint, step-free question for entrances, publish; guest sees "Saved privately" | P0 | iOS | 1 | T06, T12 | — |
| P02-T16 | Photo mode (camera or library) with 2D overlays; Simulator development path with fixture images | P0 | iOS | 0.5–1 | T12 | — |
| P02-T17 | Device run: ≥ 10 trials of the [11 §5](../11-testing-and-evaluation.md#5-real-device-ar-protocol) protocol on the iPhone 13; record auto-placement rate and failures in STATUS | P0 | iOS + Data | 0.5 | all | — |
| P02-T18 | A/B `gemini-4-hydrogen` vs `gemini-3.5-flash-lite` on 20–30 permitted frames (box usefulness, latency, cost) — informs ADR-005 | P1 | Backend | 0.5–1 | T03 | — |
| P02-T19 | Places at capture time ([ADR-021](../17-decisions-and-open-questions.md#adr-021--places-are-created-at-capture-time-not-entered-by-hand)): Save-to-place takes the phone's fix (`gps_capture` + accuracy), lists nearby AccessLens places (~150 m viewport), offers "Add this place" (`POST /v1/places`: typed name + category, fix adjustable on a map → `map_pin`, optional Apple Place ID as `externalRef`, `409 possible_duplicate` within 75 m); floor and checkpoint chosen or created in the same flow (checkpoint creation via Phase 04's `POST /v1/places/{id}/checkpoints`) | P0 | Backend + iOS | 1.5–2 | T15, P04 checkpoints | — |

## 5. Expected behaviour and non-happy paths

- The camera never freezes; "Analyzing…" is non-blocking; leaving Lens cancels the request (the server may still store the suggestion privately).
- Timeouts, provider errors, invalid output and budget exhaustion map to the states in [07 §5.7](../07-api-and-ai-contracts.md#57-failure-handling); manual entry always remains possible.
- No automatic marker when tracking was limited, the epoch changed, the response is > 60 s old, or fewer than 3 of 9 samples hit; the finding shows "Not placed" with Place actions.
- Unconfirmed suggestions cannot be published (database constraint + service check).
- Fixture or replayed results always show the "Recorded demo result" badge.

## 6. Tests and verification

- Backend: upload validation cases, malformed-output cases ([11 §3.3](../11-testing-and-evaluation.md#33-ai-adapters-no-live-calls-in-automated-tests)), authorization (guest cannot publish, other users get 404), metadata-free stored objects, rate limits.
- iOS: geometry round-trip tests; Lens state-machine tests with fakes.
- Device: the protocol in T17; record device model, iOS version, lighting, results.
- Manual: VoiceOver can confirm a finding from the tray and place it with "Place at centre".

## 7. Definition of done and exit gate

**Exit gate:** on the physical iPhone at a real, permitted location, one analysis returns suggestions, ≥ 1 marker is anchored (method recorded), a confirmed observation is published to the seeded place, and STATUS records the measured latency and placement results. Carry forward: observation IDs for tour hotspots, measured latency, known failure modes.

## 8. Risks

| Risk | Mitigation |
|---|---|
| Boxes too loose for automatic placement | Tap-to-place is first-class; A/B models; floor-biased sampling |
| No planes on blank walls (non-LiDAR) | Ask the user to aim at textured surfaces; tap-to-place |
| Provider key/billing late | Fixture provider; manual entry |
| Swift 6 concurrency friction | Swift 5 mode for `SpatialKit` only |
| Privacy of bystanders | Capture without people; P1 on-device face blur |

## 9. Task status and evidence (2026-11-27)

| ID | Status | Evidence |
|---|---|---|
| P02-T01 | DONE | Migration `0004_p02_lens` (`fb0c5a0`, pushed) + `0006_p02_ai_fields` (`2f641a3`): six tables, 06 §5 trust constraints; `test/integration/lens-schema.test.ts` (30 tests: every enum CHECK equals the contract registry; `ai_suggestions_stay_private`, `rejected_not_published`, `published_needs_place_and_confirmer`, `public_media_is_clean` reject violations); applied to dev DB `accesslens` and `accesslens_test_p02`. `observations.connection_id` FK added by Phase 04 (`0005`) |
| P02-T02 | DONE (backend) | `b175dbc` media pipeline (sniff JPEG/PNG, HEIC refused, byte/pixel limits, sharp autoOrient re-encode without EXIF/GPS/XMP/ICC, opaque key, private object) and `5f688c0` DB-backed scans/frames, idempotent by `(scanId, clientFrameId)`; tests `test/unit/media.test.ts`, `test/integration/media.test.ts`, `lens-api.test.ts` (stored keyframe has no EXIF; the camera make written into the test JPEG is absent). Device location is deliberately not stored |
| P02-T03 | DONE | `4b680b0` Gemini adapter (`box_2d` → canonical, attribute filtering, one repair, one retry, safety → empty), prompt `kf-2026.11-1` as a TS module; 32 unit tests with mocked fetch; wired in `5f688c0`. **Live check 2026-11-27 (founder's paid AI Studio key, `gemini-3.5-flash-lite`, ADR-005 update):** one synthetic SVG stairs + door frame (768×1024, no people) — adapter direct: 2.3 s, 2,376 in / 316 out tokens, estimate $0.0015, canonical valid; stairs box [0.10, 0.52, 0.90, 0.97] vs drawn [0.10, 0.51, 0.90, 0.98], door box matches the drawn rectangle; **visible step count 7 for 6 drawn steps** (model error — human confirmation needed). Full API path in-process against `accesslens_test_p02`: 200, contract-valid, `provider: gemini`, `isFixture: false`, suggestions private/suggested, 1.9 s. One synthetic frame only: no accuracy claim. Claude Haiku adapter (P1) not started |
| P02-T04 | DONE | `5f688c0`: post-rules (invalid/tiny boxes → null, IoU > 0.7 merged, human-only and non-applicable attributes dropped), suggestions persisted private with model visibility and limitations, failures recorded with status; `notSeenInFrame` + notices server-side |
| P02-T05 | DONE | `5f688c0`: per-minute (6) and per-day (guest 20 / contributor 200) limits from `ai_analyses`, global daily budget `AI_DAILY_BUDGET_USD` (estimate; fixture costs 0), one concurrent analysis; 429 with `Retry-After` tested |
| P02-T06 | DONE | `5f688c0`: PATCH confirm/correct/reject (owner only, published → 409), manual entry, anchors (`ar_session` only), publish (contributors; skips `not_reviewed`, `rejected`, `no_place`, `checkpoint_mismatch`, `fixture_data` — fixture suggestions never reach a real place), GET/DELETE scan; `lens-api.test.ts` 9 tests |
| P02-T19 | IN_PROGRESS (code done; device unverified) | Backend `dcfc03d` (`POST /v1/places`, 4 tests). iOS `91601c8` CaptureFeature: GPS fix with accuracy (map pick if denied), nearby places (150 m bbox, plus 2 km so T Blok shows with a poor indoor fix), Add this place (typed name/category, draggable pin → `map_pin`, Apple Place ID only), 409 candidates sheet, floor/checkpoint choose or create (Phase 04 endpoint), entrance step-free question, publish preview with attestations, guest → Saved privately + invite. CaptureFeatureTests 13/13; fixture flow against the API on 3320 via the live services (409 candidate T Blok at 7.9 m, guest 403, `fixture_data` skip) |
| P02-T07, T09–T11, T13, T14 | IN_PROGRESS (code done; device unverified) | SpatialKit `4c4c7a3` (T10 geometry), `90a6182` (T09 keyframe capture, upright JPEG with Exif/TIFF/GPS/IPTC/XMP removed), `308db19` (T11 resolver, T13 tap/centre, T14 label projection ~30 Hz), `3a6c643` (T07 session controller: tiers, tracking codes, epoch, motion warning, coaching). **49 SpatialKitTests pass on the iPhone 17 Pro simulator** (four orientations, scaled uploads, ray/projection maths, every aggregation rejection, staleness, merge/limits); app builds. Not run on a device: tracking, raycasts, depth, markers, labels, real portrait orientation `.right` |
| P02-T08, T12, T15, T16 | IN_PROGRESS (code done; device unverified) | `7e37a8d` Domain models/fakes, `87345d9` live services (response capture keeps Retry-After, 409 candidates, skip codes), `ee2dd42` server fix (meta part sent as application/json), `91601c8` LensFeature + app wiring: consent naming the server's provider (fixture → "no photo is sent to a third party"), safety card, Lens state machine (07 §5.7 states, manual entry always), AR Lens screen with markers/labels/Place at centre, findings tray + detail, photo mode with two drawn demo images. LensFeatureTests 18/18, LensMappingTests 13/13; app builds for the iPhone 17 Pro simulator and for a generic iOS device (Demo config). UI not tapped through on the simulator; nothing on a device yet |
| P02-T17 | NOT_STARTED — needs the founder on site | ≥ 10 trials of the 11 §5 protocol on the iPhone 13 at T Blok; cannot be done from the Mac |
| P02-T18 | SKIPPED (founder decision, ADR-005 update 2026-11-27) | The hackathon model is `gemini-3.5-flash-lite`; the Hydrogen A/B was made optional and Flash-Lite's box quality on campus frames is measured in T17 instead. Not run, to avoid spending on a model that is not used (≈ $0.30 for 25 frames × 2 models if wanted later) |

Full backend suite on `accesslens_test_p02` at `dcfc03d`: **215/215 passed** (whole working tree, incl. other sessions' files).

