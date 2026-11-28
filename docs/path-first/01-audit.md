# 01 — Audit: why Live 2.0 painted objects instead of showing a way

> **Date:** 2026-11-28 · **Scope:** the live Lens (on-device segmentation, tracking, traversability, overlay, HUD) and the live cloud prompt. Mapped indoor routing is audited and built by the indoor-platform session ([docs/indoor-platform/](../indoor-platform/)), not here.
> **Evidence levels used below:** *code* (read in the repository), *replay* (shipping code run on real frames on the Mac, [08 §2](08-test-and-performance-report.md#2-replay-on-real-frames)), *screenshot* (founder's iPhone screenshots IMG_7161–7167, `~/Downloads`, not committed), *Gemini run* ([08 §3](08-test-and-performance-report.md#3-live-prompt-v1-vs-v2)). Nothing here was measured on the iPhone (the iPhone 13 was "unavailable" in `devicectl` throughout).

## 1. Baseline (before this work)

| Item | State | Evidence |
|---|---|---|
| Live scanning, pause/resume, lifecycle, separate live-cloud opt-in | works (Simulator/unit) | docs/live-2/STATUS §1 |
| On-device model | Apple Core ML **DETR ResNet-50 semantic segmentation F16P8**, 448×448, `semanticPredictions` Int32 class per pixel, 201-slot COCO-panoptic label list (133 named) | model file metadata; [02 §1](02-research-and-decisions.md#1-on-device-model-what-it-can-and-cannot-do) |
| iOS package tests | all pass (≈290 tests, iPhone 17e Simulator) | run 2026-11-28 02:16 |
| Labelled evaluation (11 real frames) | recall 63 % strict / 79 % lenient, 0 false positives | `scripts/live-eval/run-eval.sh`, reproduced today |
| Physical iPhone | **never measured** | docs/live-2/STATUS §3 |

## 2. Screenshot review (IMG_7161–7167, founder, 02:04 on the phone)

| # | What the screen shows | Finding |
|---|---|---|
| 7161–7163 | Glass door: amber dashed outlines and fill over the frames, the glass, parts of the room seen through it and floor; "Door · may be blocking the way" both as a floating pill and in the bottom panel | Door region is huge and noisy; duplicated warning; cloud-only line "Threshold, Chair, Table (not located)" |
| 7164 | Almost only floor; a chair cut off in the top-right corner is "at the edge of the estimated path · about 2.8 m" (amber) | Path relevance noise: a corner object far off-centre triggers a warning |
| 7165 | Two office chairs as **one** red region "in the estimated path" | Adjacent chairs merged |
| 7166–7167 | Lab with a clear central aisle; side chairs/tables amber "at the edge"; two overlapping floating labels; three-row bottom panel with truncated text | No passage shown; side furniture noisy; cluttered HUD |
| all | "Hazır" (tracking) + "CANLI" (live) + "Profil 2" + pause + "…" + AR/Photo + Findings (0) + capture + Add + tab bar | Two status chips; unreadable profile label; **Findings (0)** while live objects are on screen (saved vs live confusion) |

Mask alignment itself looks right in 7165 (the red outline follows the chair backs, arm rests and bases), so a **coordinate-transform bug is not the main problem**.

## 3. Root causes (ranked, with evidence)

| # | Symptom | Root cause | Kind | Evidence |
|---|---|---|---|---|
| R1 | No useful path shown | Floor pixels were used **only** to test whether an object touches the floor. There was no ground/free-space representation, no passage, no planner; the "estimated path" was a fixed band along the camera heading (0.9 m wide, analysis width). | design gap | code: `InstanceExtractor` (walkable = contact test), `TraversabilityEngine` (heading band) |
| R2 | Side furniture triggers amber alerts | Relevance = distance from the camera-heading line: `inPath` within ±0.45 m, `atEdge` within a further 0.25 m → amber; image-only: a central band 0.30–0.70 and an edge band 0.18–0.82 of the image width. Anything near the camera direction is "potential", whatever the aisle looks like. | design | code: `TraversabilityEngine.assess`; screenshots 7164, 7166–7167 |
| R3 | Adjacent chairs as one region | (a) The model is **semantic** (one class per pixel, no instance ids), so touching chairs are one connected region of label `chair` — a model property. (b) The extractor additionally merged same-label fragments ≤ 2 % apart in any direction. | (a) model limitation · (b) pipeline rule | model output description (*"Array of integers … the class of the corresponding pixel"*); code `mergeGap`. **Replay:** changing (b) changed nothing on the 11 labelled frames (37 → 37 predictions, same recall) → in practice (a) dominates. |
| R4 | Door masks over glass, frames, background | `door` in this model is COCO-panoptic **`door-stuff`, a *stuff* (amorphous) class** (`isthing: 0`): frames, glass panels and what is seen through them are labelled one region. Renderer filled the whole region amber. | model limitation + presentation | panopticapi categories (02 §1); replay: door covers up to **64 %** of a frame, > 10 % in 12/61 frames; elevator frame shows the door label spreading over doors and side panels with holes |
| R5 | Ramps not detected | **No `ramp` (nor `curb`) label exists** in the model, so no confidence threshold could ever find one on the phone. In the cloud, prompt `live-2026.11-1` was obstacle-first (rule 1: *"Do not limit yourself to ramps…"*), positive features were one line (rule 4), observations ordered "objects in or near the walkway first" under a cap of 30. On the phone, a cloud ramp can never attach to a local track (no ramp class), so it only appeared in the text line "Also described by cloud analysis (not located)". | model limitation + prompt + UI | label list; prompt file; `LiveSummary` |
| R6 | Cluttered, duplicated HUD | Live 2.0 added a live status row on top of the existing Lens top bar and bottom bar; labels for up to 4 objects plus a 3-row summary with the same text; cloud-only list on the primary HUD; "Findings (n)" counts saved suggestions, not live observations | UX | `LensScreen`, `LiveHUD`, `LiveOverlayView` |
| R7 | Unlocalised cloud findings | By design they were not drawn (correct), but listed on the main HUD and as dashed "approximate" boxes | UX | `LiveSummary`, `approximate` layer |

Not root causes (checked): stale frames are dropped by session/epoch and the overlay is rotation-compensated (Live 2.0 tests); scale-fill without letterbox is consistent between model input and mapping (`SegmentationMap` docs + replay overlays line up with image content).

## 4. Gemini prompt/schema audit (ramps and positive features)

- The schema already has every needed code: `ramp`, `stairs`, `step`, `curb`, `threshold`, `elevator`, `handrail`, `level_change`, impact `positive_access_feature`. **No schema change is needed**; the gap is emphasis, disambiguation and ordering (R5).
- Mapping validates per observation and nulls unknown track refs (good); unmatched observations become `cloudOnly` and expire after 8 s.
- Fix: prompt `live-2026.11-2` (ramps first-class, ramp vs stairs vs curb vs flat floor, "uncertain" instead of a guess, never drop level changes/ramps for furniture). Result on 6 people-free frames: **0 invented ramps**, one missed cable vs v1 (n = 1 run per frame) — see 08 §3. **Ramp recall is untested: no real ramp frame is available.**

## 5. Diagnostic instrumentation added

- **Offline replay harness** `accesslens-app/scripts/path-first/replay.sh` (macOS, shipping SpatialKit code): per frame, the model class map → ground class grid (connected floor) → floor-boundary classes → instances (with floor-contact runs) → image-space passage; writes a diagnostic PNG and `summary.json` (outputs stay outside the repo; frames may show people).
- `scripts/live-eval/evaluate.swift` now accepts `AL_MERGE_OVERLAP=0` to reproduce the Live 2.0 merge rule for before/after comparison.
- On device: the existing *Show measurements* panel and metrics recorder (Live 2.0) remain; *Show objects outside the path* now also shows the masks/outlines/cloud boxes that the default view no longer draws.

## 6. Priorities that followed

1. Replace object painting with an **observed-ground candidate passage** (R1, R2) — Phase 01/03.
2. Make the HUD one top bar + one card + details (R6, R7), with **one general indicator** on the floor (founder feedback 2026-11-28: *"alanın hepsini tarayınca sıkıntı oluyor"*) — Phase 01/04.
3. Ramps: prompt v2 + positive-feature presentation (R5) — Phase 02. Real ramp frames are a blocker for validation.
4. Merge rule refined, honest "may be several objects" hedge (R3) — Phase 01.
5. Doors: never drawn as regions; a passage stops at a doorway ("width and door not checked") (R4).
