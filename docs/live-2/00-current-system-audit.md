# 00 — Current system audit (Live 2.0 baseline)

> **Date:** 2026-11-28 · **Scope:** the Lens path of the existing app (iOS `AccessLensKit`, backend `accesslens-backend`) before Live 2.0 · **Method:** code reading, real-frame runs on the Mac, live Gemini calls. No iPhone was connected (`devicectl`: iPhone 13 "unavailable"), so **nothing in this file was observed on a phone**.

## 1. Environment (verified 2026-11-28)

| Item | Value | How |
|---|---|---|
| Repo / branch | `~/dev/hackathon`, `main`; another session had uncommitted Lens/Capture/UI-test edits (preserved) | `git status` |
| iOS target / Swift | iOS 18.0 deployment, Swift 6 language mode, Xcode 26.4 (iOS 26.4 SDK) | `project.yml`, `Package.swift` |
| Backend | NestJS 11 + Fastify, TypeScript, PostgreSQL 18/PostGIS on 5433, zod contracts → OpenAPI → Swift OpenAPI generator | `package.json`, `packages/contracts` |
| AI provider | `AI_PROVIDER=gemini`, `GEMINI_MODEL=gemini-3.5-flash-lite` (names only; key never read into logs) | `.env` keys |
| Model ID validity | **Works**: 12 live calls on 2026-11-28 returned valid structured output (§3) | live calls |
| Devices | iPhone 13 (A15, **no LiDAR**, iOS 26.6) paired but not connected; no Tier A device available | `devicectl list devices` |
| Existing ML assets | none in the repo; no Core ML tooling (`coremltools`, `ultralytics`) installed | `find`, `pip list` |

## 2. How a frame travelled before Live 2.0

```text
Lens tab → (Safety card → consent) → ARWorldTrackingConfiguration (planes; Tier A depth+mesh)
  ↓ user presses Analyze (only trigger)
ARSessionController.captureKeyframe() → FrameSnapshot.copy (deep copy) → KeyframeCapture: upright JPEG ≤1536 px, no metadata
  ↓ POST /v1/scans/{scanId}/frames (multipart; stored as media + scan_frame + ai_analysis + observations rows)
GeminiAnalysisProvider (prompt kf-2026.11-1, schema: 18 AI feature types) → mapGeminiOutput → KeyframeAnalysisV1 (max 20) → postProcess
  ↓ 200 KeyframeAnalysisResponse
LensModel.handle → for each finding: AnchorResolver (3×3 raycast/depth samples inside the box) → MarkerStore pin + SwiftUI label
```

Files: `SpatialKit/Session/ARSessionController.swift`, `SpatialKit/Capture/*`, `SpatialKit/Anchoring/*`, `LensFeature/LensModel.swift`, `LensFeature/LensScreen.swift`, backend `src/analysis/*`, `src/scans/*`, prompt `src/analysis/prompts/kf-2026.11-1.ts`.

## 3. Problem 1 — "a chair in my path is not reported": root cause with evidence

**Where it was lost:** at the **prompt/schema** layer — the model was never asked for it. Not in filters, not in rendering, not in frame selection (the frame reached Gemini).

- `kf-2026.11-1` frames the task as "record the **physical features of buildings**" and gives a fixed list (stairs, ramps, doors, …). The provider schema's `featureType` enum has no chair/table/bag/box; movable furniture could only land in `obstruction` with `kind: furniture`, which the wording does not invite.
- Downstream rules would *not* have dropped a chair had it been returned (`mapGeminiOutput` keeps every AI type; `postProcess` only nulls tiny boxes and merges same-type IoU > 0.7; the app shows every non-rejected finding). The 20-observation cap is not the cause for these scenes.

**Reproduction (real T Blok frames from the phone, people-free crops; same model `gemini-3.5-flash-lite`, 2026-11-28):**

| Frame | Old prompt `kf-2026.11-1` | New prompt `live-2026.11-1` |
|---|---|---|
| chairs-walkway (2 office chairs, cable, raised floor edge) | `surface` — **0 chairs** | chair ×2 (`at_walkway_edge`), **cable (`trip_hazard`)**, threshold (`in_walkway`) |
| chairs-lab (3 chairs, desk) | `step` — **0 chairs** | threshold, chair ×2, table |
| broom-corner | door, surface | door, column, other_object (`may_narrow_passage`) |
| corridor | threshold | threshold |
| elevator | door, surface | door, column (elevator not named — see risks) |
| stairs | stairs, handrail ×2 | stairs (`level_change`), handrail ×2 (`positive_access_feature`) |

Latency 1.36–1.85 s per live call; 12 calls ≈ **$0.0165** total (price-table estimate). Script: `accesslens-backend/src/scripts/live-prompt-compare.ts`; raw results `accesslens-backend/var/eval/live/results-*.json` (gitignored with the frames). **n = 6 frames: evidence of the cause, not an accuracy figure.**

## 4. Problems 2–4 — point markers, unclear visuals, manual button

| Problem | Evidence in code |
|---|---|
| 2. One point per object | `AnchorResolver` turns a box into **one** world transform; `MarkerStore` draws a RealityKit marker; `MarkerLabels` puts a SwiftUI capsule at its projection. No masks exist anywhere in the app. |
| 3. Visual clarity | Labels are the only on-camera element; no outline of the object, no relation to the path, colour/labels identical for "in the way" and "nearby". |
| 4. Manual only | `LensModel.analyze()` is called only from the Analyze button; one request at a time; nothing runs between presses. |

## 5. What was reusable (and reused)

- `FrameSnapshot` / `PixelBufferCopy` (deep copy, never retaining `ARFrame`), `ImageTransform` (sensor ↔ upright), `CameraIntrinsics`, `SessionEpochTracker`, the coaching overlay and motion warning (`ARSessionController`).
- The Gemini adapter's transport (retry/backoff, key handling, pricing) — extended with `generateStructured`.
- `LensFailure` error mapping, consent store, `DomainError`, the OpenAPI pipeline and `ResponseCapture`.
- AccessDNA (`NeedsProfileBody`, templates, `aidClearWidthCm` that is never guessed) — mapped to `MobilityNeeds`.
- The reviewed save flow (Analyze → findings → review → save to place) — kept as **Capture for review**.

## 6. Other findings

- The existing safety card and consent text said "nothing leaves your phone until you tap Analyze" — true before, now updated because live cloud frames (opt-in) also leave the phone (`CloudConsent.swift`, `Info.plist`).
- `SpatialKitTests` are not in the app scheme's test action; they run through the package scheme (`AccessLensKit-Package`). Documented in 07.
- `FindingsTray.swift` still says "…and tap Analyze." in its empty state; that file had another session's uncommitted edits, so it was left untouched (follow-up in STATUS).
