# Phase 07 — Advanced Spatial Intelligence

> **Phase status:** NOT_STARTED · **Last updated:** 2026-11-27
> **Read first:** [12 Roadmap](../12-roadmap.md) → this file → [03 Feasibility](../03-technical-feasibility.md) · [09 Spatial experience](../09-spatial-experience.md) · [11 Testing & evaluation](../11-testing-and-evaluation.md) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

Make the spatial features measurably reliable before expanding them: a proper evaluation dataset, a decision on on-device detection, validated AR measurements, persistent or relocalised anchors where they work, and better remote exploration (360° at scale, RoomPlan geometry, a 3D twin pilot).

**User value:** contributors capture faster and with fewer corrections; people planning visits get measured widths and slopes (with stated uncertainty) and richer interior views; returning visitors can see previously mapped features in AR where relocalisation has been shown to work.

## 2. Scope

**In scope:** evaluation dataset v1 (≥ 500 labelled keyframes) and a repeatable evaluation harness; model/prompt comparison across providers; on-device detection feasibility study (licence-clean data and model, Core ML conversion, on-device benchmarks); throttled automatic analysis mode; AR measurement validation study; `ARWorldMap` relocalisation at pilot venues; evaluation of visual positioning services; venue local frames; RoomPlan import; 360° capture at scale; one 3D-twin pilot venue.

**Out of scope:** anything presented to users as reliable before its evaluation report exists; custom model training without a licence-clean dataset; navigation or obstacle-avoidance features (excluded by the safety boundary).

## 3. Dependencies, assumptions, entry criteria

- **Depends on:** Phase 06 (consent flows for dataset contribution, media pipeline, moderation).
- **Assumptions:** access to at least one LiDAR iPhone and one non-LiDAR iPhone; a 360° camera for the pilot venues; budget for annotation (paid annotators or trained volunteers).
- **Entry criteria:** dataset collection protocol approved (consent, permission, privacy, storage) as specified in [11 §6](../11-testing-and-evaluation.md#6-ai-evaluation-dataset-and-metrics).

## 4. Deliverables and task checklist

| ID | Task | Priority | Owner role | Effort | Depends on | Parallel with |
|---|---|---|---|---|---|---|
| P07-T01 | Dataset v1: collect ≥ 500 keyframes across ≥ 30 locations with hard negatives and adversarial text; two-annotator labels; adjudication; agreement report | P0 | ML/data + volunteers | 10–15 + annotation | Phase 06 consent | T02 |
| P07-T02 | Evaluation harness: run any provider/model/prompt against the dataset; metrics from [11 §6.3](../11-testing-and-evaluation.md#63-metrics-reported-per-model--prompt-version); cost and latency; versioned reports | P0 | Backend/ML | 3–4 | — | T01 |
| P07-T03 | Provider and prompt comparison; update [ADR-005](../17-decisions-and-open-questions.md#adr-005--ai-provider-for-the-mvp-behind-an-abstraction) with measured results | P0 | ML | 2–3 | T01, T02 | — |
| P07-T04 | On-device detection study: candidate datasets/models with licences compatible with a closed-source app; Core ML conversion; latency, memory, thermal and accuracy on target devices; go/no-go | P1 | iOS/ML | 8–12 | T01, T02 | T05 |
| P07-T05 | Throttled automatic analysis mode (scene-change detection, one request in flight, caps, thermal and battery rules) behind a setting, off by default | P1 | iOS + backend | 4–5 | T03 | T04 |
| P07-T06 | AR measurement validation: width and slope with AR (LiDAR and non-LiDAR) versus tape/level on ≥ 30 features per tier; error distributions; method uncertainty defaults; engine allowlist decision | P0 | iOS + field team | 6–8 | — | T07 |
| P07-T07 | Same-device relocalisation with `ARWorldMap` at pilot venues: success rate over days, lighting changes and furniture moves; UX for "re-show mapped features" | P1 | iOS | 5–7 | — | T06 |
| P07-T08 | Visual positioning services evaluation for cross-device persistent anchors (coverage in the pilot city, indoor support, privacy, cost, licence) — written recommendation only | P2 | iOS | 3–4 | T07 | — |
| P07-T09 | Venue local frames: data model, alignment of checkpoints and tour nodes, floor-plan mini-map | P1 | Backend + iOS | 4–6 | — | T10 |
| P07-T10 | RoomPlan import (LiDAR): capture rooms, store USDZ privately, extract door openings as measurement *candidates* (validated before use), align to venue frame | P2 | iOS | 6–8 | T06, T09 | — |
| P07-T11 | 360° at scale: capture guide, nadir patching, multi-resolution delivery, orientation (north offset) for directional transitions | P1 | Data + backend + iOS | 5–7 | Phase 06 media jobs | — |
| P07-T12 | 3D-twin pilot at one venue (photogrammetry or splats, chosen from [03 §6](../03-technical-feasibility.md#6-panoramas-3d-and-persistent-anchors)); viewer prototype; clear labelling of method, date and limits | P2 | iOS/3D | 8–12 | T09 | — |

## 5. Data, API and migration changes

- `venue_frames` table; `local_xyz` + `frame_id` on checkpoints and tour nodes ([06 §4.10](../06-data-model.md#410-later-tables-outline)).
- `spatial_anchors.frame_kind = ar_world_map` with world maps stored as private media.
- Measurement methods `ar_measure_lidar` / `ar_measure` move onto the engine allowlist **only** if T06 supports it, with method-specific uncertainty defaults (catalog version bump, fixtures updated).
- `tours.kind = mesh_3d` assets; new media kinds as needed.
- Evaluation reports stored as versioned documents (not in the production database).

## 6. Implementation notes and expected behaviour

- No feature in this phase reaches users before its evaluation report is in [STATUS](../STATUS.md) and the related decision record is updated.
- On-device detection, if adopted, only **proposes** findings like the cloud model does; human confirmation stays mandatory.
- Relocalised markers are shown only when ARKit reports successful relocalisation, and fade out when tracking degrades.
- RoomPlan output is geometry, not a guarantee of accessibility: door widths from it are candidates until verified.

## 7. Tests and acceptance

- Evaluation reports include dataset size, per-feature recall for barrier features, misleading-positive rates, localisation quality, latency and cost per analysis.
- AR measurement report gives mean and 95th-percentile absolute error per tier and quantity.
- Relocalisation report gives success rate and time-to-relocalise across sessions.
- All results reproducible from versioned data and code.

## 8. Definition of done and exit gate

Done when every P0 task has a published report and the corresponding product decision (adopt, defer or drop) is recorded in [17](../17-decisions-and-open-questions.md). Features adopted are behind flags until a pilot cohort has used them.

## 9. Risks

| Risk | Mitigation |
|---|---|
| No licence-compatible dataset with the needed classes | Build our own from Phase 06 consented contributions; keep cloud analysis |
| AR measurements too inaccurate on non-LiDAR devices | Restrict to LiDAR, or keep as "estimate (not used)" |
| Relocalisation unreliable in changing venues | Keep markers session-only; rely on list and tour views |
| 3D capture privacy (people, sensitive rooms) | Capture outside opening hours with permission; redaction; exclude sensitive spaces |

## 10. Carry into Phase 08

Measured reliability numbers for the pilot proposal, the venue local frame model, and a decision on which spatial features are pilot-ready.
