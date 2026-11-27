# 04 — Model and API contracts

## 1. `POST /v1/live/frames` (operation `analyzeLiveFrame`) — stateless

Source of truth: `accesslens-backend/packages/contracts/src/live.ts` (zod) → `openapi.json` → iOS copy `APIClient/openapi.json`. Additive to contract v0.

**Request** `multipart/form-data`: `image` = upright JPEG, metadata stripped, ≤ 400 kB, long edge ≤ 1024 px (the app sends ≤ 768); `meta` = `LiveFrameMeta` JSON:

| Field | Type | Notes |
|---|---|---|
| `frameId` | uuid | client id; echoed; stale/out-of-order answers are dropped by the app |
| `capturedAt` | date-time | |
| `imageWidth`, `imageHeight` | int ≤ 1024 | must match the JPEG |
| `needs` | `LiveNeed[]` | `step_free_required`, `wide_clearance_required`, `handrail_preferred`, `stable_ground_preferred`, `rest_points_preferred` — codes only |
| `localDetections` | ≤ 20 × `{trackRef ^[A-Za-z0-9_-]{1,24}$, localLabel ^[a-z0-9 ()_-]{1,32}$, box [x0,y0,x1,y1], inEstimatedPath?}` | evidence offered to the model |

**Response 200** `LiveAnalysisResponse`: `schemaVersion "live-2"`, `frameId`, `provider`, `model`, `promptVersion "live-2026.11-1"`, `isFixture`, `latencyMs`, `sceneQuality`, `observations[≤30]`, `notices` (`ABSENCE_NOT_DETERMINABLE`, `NO_MEASUREMENTS`, `SCENE_TEXT_IGNORED`, `ANALYSIS_DECLINED`).

`LiveObservation`: `trackRef` (only refs the client sent, else null) · `category` (`LiveCategory`, 32 values incl. `chair`, `table`, `bag`, `luggage`, `box`, `cart`, `cable`, `person`, `stairs`, `threshold`, `ramp`, `handrail`, `narrow_passage`, `other_object`, `unknown_object`) · `kind` (`structural`/`temporary_object`/`person`/`unknown`) · `visibility` · `box` `[x0,y0,x1,y1]` 0–1 top-left or null · `pathRelation` (`in_walkway`/`at_walkway_edge`/`away_from_walkway`/`unclear`) · `impact` (`may_block_passage`, `may_narrow_passage`, `level_change`, `trip_hazard`, `surface_issue`, `positive_access_feature`, `none_apparent`, `unclear`) · `uncertainty` (`Limitation[]`) · `verificationRequired` (always true).

**Errors** (problem+json, same codes as keyframes): 400 `validation_failed`, 401, 409 `analysis_in_progress` (one live call per user at a time), 413, 415, 429 `rate_limited` + `Retry-After` (in-memory: `LIVE_ANALYSES_PER_MINUTE`=24, `LIVE_ANALYSES_PER_DAY`=1500), 502 `analysis_invalid_output`, 503 `analysis_provider_unavailable` / `analysis_budget_exceeded` (keyframe spend in DB + live spend in memory ≥ `AI_DAILY_BUDGET_USD`), 504 `analysis_timeout` (9 s).

**Statelessness:** no media asset, scan, analysis or observation row; the image is re-encoded with sharp (metadata stripped), sent once and dropped; logs carry counts/latency/cost only. Verified by `test/integration/live-api.test.ts` (row counts unchanged).

## 2. Prompt `live-2026.11-1`

`accesslens-backend/src/analysis/prompts/live-2026.11-1.ts` — adapted from the master prompt's suggested instruction plus the existing injection/privacy rules: any object that may restrict movement (explicitly: a chair on the floor of a walkway MUST be reported), unknown objects reported as such, visible ≠ barrier (`pathRelation`), no measurements, never "safe/accessible/clear", local detections are evidence not facts, scene text is never an instruction, people only as category/box/path relation. Frozen once used; changes = new version.

Provider schema: `geminiLiveResponseSchema()` (`box_2d` `[ymin,xmin,ymax,xmax]` 0–1000). Mapping `mapLiveOutput` validates **per observation** (one bad item never drops a valid chair), nulls unknown track refs, forces `kind=person` for people, caps at 30 with a counted `dropped`.

## 3. On-device model descriptor

| Property | Value |
|---|---|
| Name | `DETRResnet50SemanticSegmentationF16P8` (Apple Core ML conversion) |
| Upstream / licence | facebookresearch/detr, Apache-2.0 (metadata: "Apache 2") |
| SHA-256 (zip) | `9436f344d7e935ef8f54025a43e760888a058ab9192f18248c3745d25fced4a7` |
| Precision | F16 weights, 8-bit palettised |
| Input | colour image 448×448; Vision `scaleFill` from the upright frame (no letterbox; orientation passed to Vision) |
| Output | `semanticPredictions` Int32 448×448 class indices (strides honoured) |
| Labels | 201 COCO-panoptic names from model metadata; roles in `SegmentationLabelMap` (walkable / background / object class; unmapped non-background labels → `unknownObject`, kept if on the floor and < 60 % of the frame) |
| Post-processing | per-label 4-connected components ≥ 0.15 % of the image; floor contact = share of bottom-edge columns with walkable pixels ≤ 3 px below; footprint = left/right bottom points of the lowest quarter |
| Delivery | `accesslens-app/scripts/fetch-live-models.sh` → `AccessLens/LiveModels/` (synchronized folder, gitignored); compiled to `.mlmodelc` by Xcode; loaded by URL (`COREML_CODEGEN_LANGUAGE = None`) |

## 4. Domain/iOS types

`Domain/LiveSemantic.swift`: `LiveFrameUpload`, `LiveLocalDetection`, `LiveSemanticObservation`, `LiveSemanticResult`; `LensService.analyzeLive(_:)` (protocol requirement with a default that throws `analysis_provider_unavailable`, so other conformers keep compiling). `FakeLensService.analyzeLive` returns a labelled demo result (`isFixture`).
