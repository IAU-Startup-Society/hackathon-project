# 02 — Research and decisions

> Accessed 2026-11-28. **[V]** = verified on the page (phrase quoted), **[V-file]** = verified in the published model file / official PDF, **[NV]** = not verified. Research was time-boxed and done to settle decisions; it is not a literature review.

## 1. On-device model: what it can and cannot do

- Apple *DETR ResNet-50 Semantic Segmentation* — "trained for object detection and panoptic segmentation, configured to return semantic segmentation masks" **[V]** <https://developer.apple.com/machine-learning/models/>. Output `semanticPredictions`: "Array of integers of the same size as the input image, where each value represents the class of the corresponding pixel" **[V-file]**; input RGB 448×448 **[V-file]**. → **semantic, no instance ids.**
- Labels: 201 slots, 133 named, indices = COCO-panoptic ids (112 `door`, 118 `floor (wood)`, 161 `stairs`, 190 `floor (other)`, 62 `chair` …). **No `ramp`, no `curb`** **[V-file]**.
- COCO-panoptic: `{"isthing": 0, "id": 112, "name": "door-stuff"}`, `stairs` and floors are also *stuff* **[V]** <https://raw.githubusercontent.com/cocodataset/panopticapi/master/panoptic_coco_categories.json>.
- Apple latency (F16, compute units All): iPhone 13 Pro Max 51 ms; F16P8 on iPhone 13 Pro Max 51.53 ms; no plain iPhone 13 row **[V]**. Mac M4 replay today: median 64 ms per frame (not a phone number).
- Licence: Apache-2.0 (model metadata "Apache 2", HF card apache-2.0) **[V]/[V-file]**; notice bundled (Live 2.0 D-L2-15).

**Decision PF-01 — keep DETR, change how it is used.** It is the only verified permissive model in the app with floor, stairs and door classes; nothing else measured solves a concrete deficiency. Use it for **ground evidence** (connected floor, where things meet the floor), not for photorealistic object masks. Ramps cannot come from it.

## 2. Depth (Depth Anything V2)

- Apple Core ML *Depth Anything V2 Small*: `DepthAnythingV2SmallF16.mlpackage` 49.8 MB, `…F16P6` 19 MB; input 518×392; output "Estimated depth map, as a grayscale output image" **[V]/[V-file]**; Apache-2.0 **[V]**; iPhone 12 Pro Max 31.10 ms (ANE) **[V]**; no iPhone 13 figure.
- Licences: Small = Apache-2.0; Base/Large/Giant = **CC-BY-NC-4.0** **[V]** <https://github.com/DepthAnything/Depth-Anything-V2>. Metric variants (Hypersim/VKITTI, "depth map in meters") exist **[V]**, their licence **[NV]**.
- Output is relative, unitless (the repo: "robust relative depth estimation") **[V]**.

**Decision PF-02 — depth deferred (not integrated).** Running a second ~20–50 MB model beside DETR on an A15 is unmeasured; the immediate deficiencies (no passage, noisy relevance, clutter) are solved with existing segmentation + ARKit planes. Relative depth would only help ordering/occlusion and must never become metres, slopes or clearances. Revisit after an on-phone benchmark of DETR alone (Phase 06). The metric variants are not used (licence unverified).

## 3. ARKit on iPhone 13 (no LiDAR)

- Plane detection horizontal/vertical: no hardware requirement stated **[V]**. Raycast targets: `.existingPlaneGeometry` "requires a plane to have a definitive size and shape", `.estimatedPlane` "planes about which ARKit can only estimate" **[V]**.
- `sceneDepth`: "captured by the LiDAR scanner" → not on iPhone 13 **[V]**; scene reconstruction: "ARKit uses the LiDAR Scanner" (sample) **[V]**, gated by `supportsSceneReconstruction`.
- Plane classification "available on iOS devices with an A12 Bionic chip or later" — **works on iPhone 13**; cases include `floor`, `table`, `seat`, `door` **[V]**.

**Decision PF-03 — floor = ARKit plane, classified `floor` first.** Select the largest plane classified `floor` ≥ 0.45 m below the camera; else the lowest large horizontal plane; else the median of 3 `.estimatedPlane` raycasts (labelled "rough"). Without one: image-only, no metres (`FloorPlaneEstimator`, `LiveVisionPipeline.estimateFloor`). 0.45 m (not 0.5 m) because seated wheelchair users hold the phone lower — an analysis value, not a standard.

## 4. Local passage planning

Standard robotics practice, applied conservatively: occupancy grid with an explicit **unknown** state, obstacle inflation by the footprint radius (configuration-space), clearance via distance transform, Dijkstra/A* with no diagonal corner cutting, smoothing only with line-of-sight re-validation.

**Decision PF-04 — bounded, session-local metric grid + image-space fallback.**
- Grid: world x/z, 0.1 m cells, ≤ 8 m radius, floor evidence expires after 6 s, blocking evidence after 10 s, both **to unknown** (never to free); an occupied cell needs 2 consecutive floor observations to clear; a floor-height change > 0.25 m clears the grid (no mixing of levels).
- Only the floor region **connected to the bottom of the image** is projected (floor seen through glass or beyond a desk row is not connected evidence); obstacles are placed by **where they meet that floor** (the first non-floor cell above connected floor, per column), never by projecting object bodies; rays < 7° below the horizon or beyond 6 m are rejected.
- Planner: hard evidence (object, wall, stairs, doorway) inflated isotropically by half the analysis width + 0.1 m; **unknown limits width only sideways** (the passage starts at the first observed floor and stops at the last). The start window is the first 0.5 m after the first observed floor straight ahead, so a passage never "starts" beyond a chair in front of the person.
- Result types: `candidate`, `blocked(reason, at)`, `noObservedStart`, `imageOnly`, `unavailable`. Never `verified`.
- Values (cell size, TTLs, margins, ranges) are analysis parameters chosen by tests, not safety standards.

**Decision PF-05 — one general indicator (founder, 2026-11-28).** The overlay draws one thin dashed line on the floor along the candidate passage and a stop bar where it ends; at most one relevant object is marked where it meets the floor. No filled masks or outlines by default. (Founder: *"alanın hepsini böyle taramak yerine genel bir belirteç yapsak olmaz mı"*.)

## 5. Gemini (semantics, not path authority)

- Bounding boxes "[ymin, xmin, ymax, xmax] normalized to 0-1000" **[V]** (image-understanding docs, ai.google.dev → aistudio.google.com/docs). Structured output via `response_json_schema`; "Not all JSON Schema features are supported" → validate server-side **[V]** (already done per item in `mapLiveOutput`).
- Model: unchanged (`GEMINI_MODEL` from `.env`, currently a Flash-Lite model); no paid-setting change.

**Decision PF-06 — prompt `live-2026.11-2`, same schema.** Ramps/step-free transitions first-class with explicit ramp/stairs/curb/flat-floor disambiguation and "uncertain" instead of guesses; never drop level changes or ramps for distant furniture; stricter walkway relation. All v1 safety, privacy and injection rules kept verbatim (unit-tested). No contract or OpenAPI change (only the `LIVE_PROMPT_VERSION` constant). The deterministic engine still decides relevance; cloud boxes are never drawn as anchors and give a left/ahead/right hint only while the camera turned < 15° since that frame.

## 6. Accessibility references (pilot in İstanbul) — references, not rules

- *Planlı Alanlar İmar Yönetmeliği* Madde 30(9): "…engellilerin erişimine yönelik TS 9111 Standardına uyulması zorunludur" **[V-file]** <https://www.mevzuat.gov.tr/MevzuatMetin/yonetmelik/7.5.23722.pdf>. TS 9111 edition (Kasım 2011?) **[NV against TSE]**.
- Ministry monitoring form (Aile ve Sosyal Hizmetler Bakanlığı, based on TS 9111 etc.) **[V-file]**: ramp slope by rise (≤ 15 cm: 1:10; 16–50 cm: 1:11; 51–100 cm: 1:12; > 100 cm: 1:16) — the form itself says these are *not* for new ramps (TS 9111 Çizelge 1 applies, values **[NV]**); ramp clear width ≥ 100 cm; interior doors ≥ 80/85/90 cm depending on approval date; thresholds ≤ ±0.6 cm.
- UN CRPD Art. 9 (access to the physical environment) **[V-file]**; ADA 2010 405.2 ramps ≤ 1:12, 404.2.3 doors ≥ 815 mm — **US only** **[V-file]**.

**Decision PF-07 — no compliance claims; personal values first.** The app never checks code compliance. Local analysis uses the person's own `aidClearWidthCm` or the labelled 0.9 m analysis width; slopes and thresholds are never estimated from the camera. Jurisdiction values may appear only as cited reference text in mapped data (indoor-platform), configurable per region.

## 7. Datasets for future ramp/curb models (P2)

| Dataset | Verified categories | Licence | Usable commercially? |
|---|---|---|---|
| Image Dataset of Accessibility Barriers (Zenodo 6382090) | steps 3,564, stairs 1,492, **ramps 143**, grab bars (boxes) **[V]** | CC-BY-4.0 **[V]** | yes, with attribution |
| Project Sidewalk | curb ramps, missing curb ramps, obstacles, surface problems (prose) **[V]**; label ids **[NV]** | CC0 **[V]** | yes (outdoor, US, panorama-based) |
| Mapillary Vistas | `curb`, `curb-cut` **[V-file]** | CC BY-NC-SA (search snippet) **[NV]** | no, without a separate licence |

No indoor pixel-level ramp dataset was found **[NV]**. A real ramp detector needs our own consented, annotated captures.

## 8. Accessible iOS UI

HIG: default control 44×44 pt (minimum 28×28), respond to Reduce Motion, VoiceOver descriptions, Dynamic Type to 200 %, contrast 4.5:1 (text ≤ 17 pt) **[V]** <https://developer.apple.com/design/human-interface-guidelines/accessibility>. Applied: 44 pt controls, colour never the only cue (icons + text + dash patterns), the card is one VoiceOver element with a hint, no animation in the overlay (no motion to reduce), alerts rate-limited (≥ 4 s, only on candidate ↔ blocked changes).

## 9. Decisions log (summary)

| ID | Decision | Status |
|---|---|---|
| PF-01 | Keep DETR; use it for ground evidence, not object painting | made |
| PF-02 | Depth Anything V2 Small deferred until a phone benchmark; never metric | made |
| PF-03 | Floor from ARKit planes (classified floor first), else rough estimated plane, else image-only | made |
| PF-04 | Session-local 0.1 m ground grid with unknown state + inflated planner; candidate only | made |
| PF-05 | One general indicator on the floor; no masks by default (founder) | made |
| PF-06 | Prompt `live-2026.11-2`, same schema | made; ramp recall unvalidated |
| PF-07 | No compliance claims; personal values first | made |
| PF-08 | Wheelchair (manual-wheelchair template) is the Lens default when no profile is active, labelled "default" | made |
| PF-09 | Mapped indoor routing (AccessPath) is owned by the indoor-platform session (`engine/src/route.ts`, `RouteFeature`); this work does not build a second router | agreed between sessions 2026-11-28 |
| PF-10 | Side-by-side same-label fragments are merged only across a hair-thin occluder with the same floor line; "may be several chairs" is a details-only hedge | made |
