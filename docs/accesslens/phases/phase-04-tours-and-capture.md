# Phase 04 — AccessView + AccessCapture

> **Phase status:** NOT_STARTED — requires founder approval · **Last updated:** 2026-11-27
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
