# Phase 04 — AccessView + AccessCapture

> **Phase status:** IN_PROGRESS — exit gate met except the manual VoiceOver run on a phone (hotspots done 2026-11-27, §9.2); started 2026-11-27 in parallel with 02 and 03 ([PARALLEL-WORK](../PARALLEL-WORK.md)) · **Last updated:** 2026-11-27
> **Read first:** [12 Roadmap](../12-roadmap.md) → this file → [09 Spatial experience §6](../09-spatial-experience.md#6-accessview-tours) · [06 Data model §4.3, §4.8](../06-data-model.md#48-tours-accessview) · [07 API §4.8–4.9](../07-api-and-ai-contracts.md#48-media-uploads-photos-panoramas) · [04 UX §5.7–5.8](../04-ux-and-design-system.md#57-save-to-place-capture-flow) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

Let people explore one real pilot venue remotely through a connected walkthrough whose hotspots open the same evidence records shown on the map, and give contributors the richer capture flow (create places and checkpoints, measurements, connections) that builds the data behind it.

## 2. Scope

**In:** tour tables and API; presigned media upload + completion; tour manifest loader (seed via API under a contributor account); photo walkthrough viewer with hotspots, labelled link buttons and the text tour; 360° viewer (P1, only with real spherical images); capture-flow extensions: create place (contributor; name and pin set by the contributor, Apple Place ID stored only as a reference), create checkpoint, measurements (P1), checkpoint connections (P1), publish attestations; capture of the pilot venue (Track D).

**Out:** in-app tour authoring UI (Phase 06), 3D twin (Phase 07), Street View publishing.

## 3. Dependencies, assumptions, entry criteria

- **Depends on:** Phase 01; hotspot observations published in Phase 02.
- **Entry criteria:** written capture permission for the venue (record who granted it); ADR-008 and ADR-019 approved.
- **Assumptions:** iPhone ultra-wide photos for the walkthrough; a 360° camera only if available (Q-DATA-01).

## 4. Tasks

| ID | Task | Priority | Owner | Effort (h) | Depends on | Parallel |
|---|---|---|---|---|---|---|
| P04-T01 | DONE | Plan §9.1. Founder's photos 2026-11-27 21:18–21:35 (iPhone 18 Pro, 24 mm, HEIC, with GPS in the originals). Frames with people left out (0813-people, 0814, 0827–0834, 7137–7141, 7144); 0813 and 7143 cropped so nobody is in frame (crops checked visually). Route corrected by the founder: B1 = floor -1, reached by the outdoor stairs right of the ground entrance; an elevator exists on -1. Originals in `~/dev/accesslens-media/tours/iau-florya-t-blok/raw/`, crops in `derived/` (outside git) |
| P04-T02 | Migrations: `checkpoint_connections`, `tours`, `tour_nodes`, `tour_links`, `hotspots` | P0 | Backend | 0.5 | P01 | T03 |
| P04-T03 | Presigned upload `POST /media/uploads` + `POST /media/{id}/complete` (size/type checks, sharp re-encode, display + thumbnail versions) | P0 | Backend | 1 | P02-T02 | T02 |
| P04-T04 | Tour API: `GET /places/{id}/tours`, `GET /tours/{id}` (with per-node text summaries), authoring endpoints, publish checks (hotspots → published observations) | P0 | Backend | 1–1.5 | T02 | T05 |
| P04-T05 | DONE | `pnpm tour:load` (`dabf858`, `9cb3f8f`). Real tour loaded and **published with the founder's approval** (2026-11-27, attestation by the founder): tour `01a21e4c-6fa7-7380-981d-9236ec7b94ab` (T Blok, version 2; version 1 is an unpublished draft of the same photos), author `accesslens-ekip` (invite contributor), manifest `22b4c47`. A fresh guest on :3340 gets 10 stops, 18 links (forward + back), 1 info hotspot (elevator sign, transcribed), floors Zemin / -1 / -2, `hasTour = true` on the place; served images 1536×2048 / 2048×… with **no EXIF/XMP/IPTC and no "iPhone" string**. Fixture tour FX-01 as before |
| P04-T06 | DONE | iOS commits `8ef0e46`, `fc0ea95`, `42fb156`, `ef7b3aa`, `a953c8d` (subagent; verified by this session). Rerun 2026-11-27 on iPhone Air: TourFeatureTests **23/23**, tour mapping suite passes (incl. a recorded live response from :3340); `testFixtureTourLinksHotspotsTextTourAndAudits` (every link, every hotspot card, text tour, `performAccessibilityAudit`) failed once in a combined run (first hotspot tap right after the accessibility audit was lost); **fixed in `9f398f0`** (wait for hittable + one retry): same combined run × 3 → TourViewerUITests **6/6**, TourFeatureTests and tour mapping pass every iteration (retry never needed). The remaining failures in that run are Phase 03's `SuitabilityMappingTests` (crash in `OpenAPIValueContainer.encode`) — not Phase 04 code. Debug coordinate mode (`-ALTourDebugCoordinates`, long-press title). Not yet seen against the real tour in the app (simulator Debug points at :3310; device server not restarted) |
| P04-T07 | DONE (automated) | Text tour list (headings per stop, points in server order, exits, "exits are not passability" note, no line limits); `testTextTourAtAX3` passes (AX3 Dynamic Type + audit). **Manual VoiceOver walkthrough on a device not done yet** |
| P04-T08 | 360° viewer (RealityKit `RealityView` virtual camera, inside-out sphere, drag/pinch, Look left/right buttons, optional gyro) with yaw/pitch hotspots | P1 | iOS | 2–3 | T06 | — |
| P04-T09 | Capture flow: create place (name, category, pin; duplicate warning), create checkpoint (type, floor, flags), step-free question reuse | P0 (place/checkpoint creation may be cut in the 4-h plan) | iOS + Backend | 1–1.5 | P02-T15 | T06 |
| P04-T10 | Measurements entry (quantity, value, unit, method, ±) and API | P1 | iOS + Backend | 1 | P03-T03 | — |
| P04-T11 | Checkpoint connections UI ("From here you can reach…", mode, direction) | P1 | iOS + Backend | 1 | T02 | — |

## 5. Expected behaviour and non-happy paths

- Tour links never imply traversability ([09 §6.4](../09-spatial-experience.md#64-tour-links-are-not-traversability-evidence)).
- Image load failure → retry; the text tour still works.
- Publishing a tour with a hotspot pointing to an unpublished observation fails with a clear error.
- Restroom imagery: door and signage only; interiors only empty and with manual review.

## 6. Tests and verification

- API: presigned flow (size mismatch rejected, metadata stripped), publish checks, tour detail contract.
- iOS: hotspot coordinate conversion tests (aspect-fit, rotation), XCUITest navigating every link and opening every hotspot, VoiceOver walkthrough of the text tour.
- Manual: images checked for people and sensitive content before publishing.

## 7. Definition of done and exit gate

**Exit gate:** a real walkthrough (≥ 3 stops) of the permitted venue is published; every hotspot opens a published observation; navigation works by touch and VoiceOver; the text tour lists everything. Carry forward: tour ID for the demo, capture lessons for Phase 07.

## 8. Risks

| Risk | Mitigation |
|---|---|
| No interior permission | Use an outdoor approach + a space the team controls; skip interior claims |
| No 360° camera | Photo walkthrough is the P0 design |
| People in images | Capture early or at quiet times; blur or retake |
| Hotspot placement takes long | Debug coordinate mode; one hotspot per stop in the 4-h plan |

## 9. Progress and evidence

Task status: `NOT_STARTED` · `IN_PROGRESS` · `BLOCKED (reason)` · `DONE (evidence)` · `SKIPPED (reason)`.

| ID | Status | Evidence / notes |
|---|---|---|
| P04-T01 | DONE | Plan and permission below (§9.1); photos and exclusions in the task table (§4) |
| P04-T02 | DONE | Migration `0005_p04_tours` (`5df3b60`): five tables + FK `observations.connection_id`; `test/integration/tours-schema.test.ts` 13/13 on `accesslens_test_p04`; applied to the dev DB; full suite 120/120 at that commit |
| P04-T03 | DONE | `dabf858`: `POST /v1/media/uploads` → signed PUT (bound to size + type, 10 min) → `POST /v1/media/{id}/complete` (size + SHA-256 check, magic bytes, Phase 02's sharp re-encode, display ≤ 2048 px + 512 px thumbnail, panorama 2:1). `test/integration/tours.test.ts`: a JPEG with EXIF **and GPS** comes out with no EXIF/XMP/IPTC and without the camera string; wrong size → 400, wrong type → 415, bad signature → 403, checksum mismatch / non-2:1 panorama → `rejected`, > 10 MB → 413, HEIC refused, viewer → 403, other user → 404 |
| P04-T04 | DONE | `dabf858`: list/detail/authoring/publish (07 §4.9). Tests (10/10 in `tours.test.ts`): drafts author-only; publish refused with `hotspot_observation_not_published` + `restroom_images_not_reviewed`, then succeeds; media become public with `redaction_status = reviewed` (contributor attestation = hackathon manual review, 10 §6); reading order + per-node summaries; hidden observation drops its hotspot; new version archives the old; signed image URL works without bearer, tampered/expired → 403. Unit: reading order, URL signer (6/6). Whole backend suite at that point: **216/216** on `accesslens_test_p04` |
| P04-T05 | DONE — see the task table (§4); **v3 with observation hotspots 2026-11-27, below** | `pnpm tour:load <manifest> [--api] [--dry-run] [--publish --i-reviewed-the-images]` creates the tour through the API as an invite-code contributor (session in `var/`). Fixture run on the dev DB via port 3340: tour `01a21e24-2582-78f0-823c-4607c9c70d45` (FX-01, version 2, 3 stops, 5 hotspots, 4 links) — labelled sample images ("SAMPLE IMAGE / ÖRNEK GÖRÜNTÜ" burned in), 4 fixture observations created and published through Phase 02's scan flow; a fresh guest reads it with observation cards flagged `isFixture`. Real manifest `seed/pilot/tours/iau-florya-t-blok.json` (5 stops, 8 links, link anchors are placeholders until the photos are in) fails `--dry-run` only because the photos are not there yet. Viewer debug coordinate mode: iOS side (T06) |
| P04-T06 | DONE | See the task table (§4) |
| P04-T07 | DONE (automated); manual VoiceOver run on a device pending | See the task table (§4) |
| P04-T08 | SKIPPED (no 360° camera — founder, 2026-11-27) | Revisit only if real spherical images become available |
| P04-T09 | MOVED to Phase 02 (P02-T19) — [ADR-021](../17-decisions-and-open-questions.md#adr-021--places-are-created-at-capture-time-not-entered-by-hand), 2026-11-27 | Place and in-app checkpoint creation now belong to Phase 02. Phase 04 supplies the backend `POST /v1/places/{id}/checkpoints` (with `floorLevelIndex`), committed early in `2e64664` (5/5 integration tests, `test/integration/checkpoints.test.ts`); the `POST /v1/places` contract already in `capture.ts` is left for Phase 02 to implement |
| P04-T10 | DONE (simulator; device pending) | Backend `b701ce7`: `POST /v1/observations/{id}/measurements` (owner of a draft, or a contributor on a published one; quantity per feature type, unit per quantity, step count whole, not in the future; every method stored, `usedForResults` only for 08 §6.1 methods) — integration test shows the engine uses the tape value (82 cm → `door.clear_width_cm`) and ignores a visual estimate. iOS `bd9a18d`: Measurements section in the Lens finding detail (valid quantities/units only, comma or dot decimals, ±, the tape-vs-estimate note, "kept but not used" label). LensFeatureTests 23/23. Not done: measurement on place detail, measurements in the publish preview (no GET for measurements yet) |
| P04-T11 | DONE (simulator; device pending) | Backend `2e64664`; iOS `e332086` + `d2fd327`: optional "From here you can reach…" step after the checkpoint in the capture flow (contributors, places with another checkpoint): target checkpoint, 8 contract modes, both ways / one-way either direction; lists existing links; 409 → "already recorded"; says a link is not passability evidence. CaptureFeatureTests 18/18 |

### 9.1 Capture plan — İAÜ Florya T Blok (P04-T01)

**Permission:** İAÜ Rectorate (Rektörlük), written, as part of the event — founder statement 2026-11-27; recorded in [STATUS §6](../STATUS.md#6-kickoff-facts-fill-in-at-the-start-of-the-hackathon) and in every tour's `capture_permission`. **360° camera:** none.

**Route (founder, 2026-11-27):** ground-floor building entrance → stairs down → floor -2 → classroom 19. No step-free route is known yet; the founder checks on site whether an elevator exists (if so it becomes an extra stop). The walkthrough's links only record that the photographer walked that way — they do not say the stairs or any other segment is usable ([09 §6.4](../09-spatial-experience.md#64-tour-links-are-not-traversability-evidence)).

| # | Stop | Checkpoint type | Level | Must show |
|---|---|---|---|---|
| 1 | T Blok entrance (outside, facing the door) | `entrance` | 0 | Door, threshold, steps/ramp if any |
| 2 | Entrance hall / lobby | `lobby` | 0 | The way to the stairs (and elevator, if any) |
| 3 | Stairs down to -2 | `stairs` | 0 → -2 | Top of the flight, handrails, step edges |
| 4 | Floor -2 corridor | `corridor` | -2 | The corridor towards classroom 19 |
| 5 | Classroom 19 door | `room` | -2 | Door, threshold, sign; one interior frame from the doorway only if empty |
| 6 | Restroom door (if near) | `restroom` | -2 | **Door and sign only**, never the interior |

Exit gate needs ≥ 3 stops (e.g. 3 → 4 → 5).

**Capture instructions given to the founder:** iPhone Settings › Camera › Formats › **Most Compatible** (JPEG; sharp cannot read HEIC, ADR-010); Live Photo and flash off; Location Services for Camera off (GPS is stripped on the server anyway). **0.5× ultra-wide**, every photo in the **same orientation** (portrait, plus a landscape backup in wide spaces); phone at chest height (≈ 1.3 m), level (grid/level on). At each stop 2–3 frames **facing the next stop**, optionally one facing back; detail frames for hotspots (handle, threshold, handrail, sign). **No people** (wait and retake), no readable personal information (named timetables, screens, name plates). Note stop name, level, time, direction. AirDrop unedited to the Mac.

**Raw media location (founder decision 2026-11-27):** `~/dev/accesslens-media/tours/iau-florya-t-blok/` — **outside the repository**. Only the manifest `accesslens-backend/seed/pilot/tours/iau-florya-t-blok.json` is committed; the loader reads images from the media folder, uploads them through the API (metadata stripped server-side) and creates the tour.

### 9.2 Exit gate (2026-11-27)

| Gate item | Status | Evidence |
|---|---|---|
| A real walkthrough (≥ 3 stops) of the permitted venue is published | ✅ | T Blok tour `01a21e4c-…94ab`, 10 stops, published with the founder's approval (§9 T05) |
| Every hotspot opens a published observation | ✅ (2026-11-27, session hackathon-e5) | Tour **v3** `01a21e85-2bd6-72a0-866b-173681afd4e1` (published; v2 archived), manifest `05f6b2d`: 8 observation hotspots + the elevator-sign info hotspot. A fresh guest on :3310 gets every observation hotspot with its published, non-fixture observation: ground entrance `stepFreeRoute: no`, outdoor stairs (handrail left only), B1 entrance `stepFreeRoute: yes` + automatic sliding door, elevator operational, inner stairs (both handrails), -2 corridor surface firm/even, classroom 19 manual swing door. Anchors placed on the served upright images. The B1 **ramp** observation (`01a21e55-96a2-…`, author `p02-sim-4603`, a simulator account, 21:47) is deliberately not linked — see STATUS §9 |
| Navigation works by touch and VoiceOver | ✅ automated / ⏳ manual | XCUITest navigates every link and opens every hotspot on the fixture tour + accessibility audits (6/6 after `9f398f0`); manual VoiceOver run on a device pending (needs founder approval for the phone) |
| The text tour lists everything | ✅ | `TextTourContent` unit tests (every stop, hotspot, exit, order) |

Dev server on :3340 stopped after the run; the shared device server (:3310) was not touched. Carry forward: demo tour ID **`01a21e85-2bd6-72a0-866b-173681afd4e1`** (v3; was `01a21e4c-…94ab`); the device server (3310 + ngrok) must be restarted with the current tree before the phone shows it; place detail has no tour slot yet (Phase 03 request in PARALLEL-WORK §10) — until then the tour opens only via `TourEntryView` wiring. Capture lessons for Phase 07: shoot people-free frames first (half of the frames had people), use 0.5× indoors, photograph each door sign.
