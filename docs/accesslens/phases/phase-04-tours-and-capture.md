# Phase 04 — AccessView + AccessCapture

> **Phase status:** IN_PROGRESS (started 2026-11-27 in parallel with 02 and 03, [PARALLEL-WORK](../PARALLEL-WORK.md)) · **Last updated:** 2026-11-27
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
| P04-T01 | Capture plan and photos: 3–6 stops (entrance → lobby → corridor/elevator → destination → restroom door), no people, consistent height; record stop names, levels and permission | P0 | Data | 0.75–1.5 | permission | T02 |
| P04-T02 | Migrations: `checkpoint_connections`, `tours`, `tour_nodes`, `tour_links`, `hotspots` | P0 | Backend | 0.5 | P01 | T03 |
| P04-T03 | Presigned upload `POST /media/uploads` + `POST /media/{id}/complete` (size/type checks, sharp re-encode, display + thumbnail versions) | P0 | Backend | 1 | P02-T02 | T02 |
| P04-T04 | Tour API: `GET /places/{id}/tours`, `GET /tours/{id}` (with per-node text summaries), authoring endpoints, publish checks (hotspots → published observations) | P0 | Backend | 1–1.5 | T02 | T05 |
| P04-T05 | Manifest loader script (`accesslens-backend/seed/pilot/tours/<venue>.json`) that uploads images and creates the tour through the API; debug mode in the viewer to read normalised tap coordinates | P0 | Backend + iOS | 0.5–1 | T03, T04 | T06 |
| P04-T06 | Photo walkthrough viewer: fitted image, hotspots at normalised positions (≥ 44 pt), labelled link buttons, cross-fade (instant with Reduce Motion), "Photo walkthrough" label, observation card on hotspot tap | P0 | iOS | 1.5–2 | T04 | T07 |
| P04-T07 | Text tour (accessible list of stops, hotspots, exits) and VoiceOver summaries | P0 | iOS | 0.5–1 | T06 | — |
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
| P04-T01 | IN_PROGRESS — plan done, photos pending | Plan and permission below (§9.1) |
| P04-T02 | DONE | Migration `0005_p04_tours` (`5df3b60`): five tables + FK `observations.connection_id`; `test/integration/tours-schema.test.ts` 13/13 on `accesslens_test_p04`; applied to the dev DB; full suite 120/120 at that commit |
| P04-T03 | DONE | `dabf858`: `POST /v1/media/uploads` → signed PUT (bound to size + type, 10 min) → `POST /v1/media/{id}/complete` (size + SHA-256 check, magic bytes, Phase 02's sharp re-encode, display ≤ 2048 px + 512 px thumbnail, panorama 2:1). `test/integration/tours.test.ts`: a JPEG with EXIF **and GPS** comes out with no EXIF/XMP/IPTC and without the camera string; wrong size → 400, wrong type → 415, bad signature → 403, checksum mismatch / non-2:1 panorama → `rejected`, > 10 MB → 413, HEIC refused, viewer → 403, other user → 404 |
| P04-T04 | DONE | `dabf858`: list/detail/authoring/publish (07 §4.9). Tests (10/10 in `tours.test.ts`): drafts author-only; publish refused with `hotspot_observation_not_published` + `restroom_images_not_reviewed`, then succeeds; media become public with `redaction_status = reviewed` (contributor attestation = hackathon manual review, 10 §6); reading order + per-node summaries; hidden observation drops its hotspot; new version archives the old; signed image URL works without bearer, tampered/expired → 403. Unit: reading order, URL signer (6/6). Whole backend suite at that point: **216/216** on `accesslens_test_p04` |
| P04-T05 | IN_PROGRESS — backend done; real manifest waits for photos | `pnpm tour:load <manifest> [--api] [--dry-run] [--publish --i-reviewed-the-images]` creates the tour through the API as an invite-code contributor (session in `var/`). Fixture run on the dev DB via port 3340: tour `01a21e24-2582-78f0-823c-4607c9c70d45` (FX-01, version 2, 3 stops, 5 hotspots, 4 links) — labelled sample images ("SAMPLE IMAGE / ÖRNEK GÖRÜNTÜ" burned in), 4 fixture observations created and published through Phase 02's scan flow; a fresh guest reads it with observation cards flagged `isFixture`. Real manifest `seed/pilot/tours/iau-florya-t-blok.json` (5 stops, 8 links, link anchors are placeholders until the photos are in) fails `--dry-run` only because the photos are not there yet. Viewer debug coordinate mode: iOS side (T06) |
| P04-T06 | IN_PROGRESS | iOS (background agent) |
| P04-T07 | IN_PROGRESS | iOS (background agent) |
| P04-T08 | SKIPPED (no 360° camera — founder, 2026-11-27) | Revisit only if real spherical images become available |
| P04-T09 | MOVED to Phase 02 (P02-T19) — [ADR-021](../17-decisions-and-open-questions.md#adr-021--places-are-created-at-capture-time-not-entered-by-hand), 2026-11-27 | Place and in-app checkpoint creation now belong to Phase 02. Phase 04 supplies the backend `POST /v1/places/{id}/checkpoints` (with `floorLevelIndex`), committed early in `2e64664` (5/5 integration tests, `test/integration/checkpoints.test.ts`); the `POST /v1/places` contract already in `capture.ts` is left for Phase 02 to implement |
| P04-T10 | NOT_STARTED | Waits for P03-T03 (`measurements`) |
| P04-T11 | IN_PROGRESS | Backend done in `2e64664` (`GET/POST /v1/places/{id}/connections`, tests); iOS UI not started |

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
