# 03 — Technical Feasibility

> **Status:** research findings (desk research 2026-11-27; nothing built or device-tested) · **Last updated:** 2026-11-27
> **Owns:** evidence about platform capabilities, versions, AI providers, detection options, backend/infrastructure, panoramas/3D/anchors and maps; the feasibility table; device tiers.
> **Sources:** IDs refer to [18 Source register](18-source-register.md). Decisions that follow from this evidence are in [17](17-decisions-and-open-questions.md).

---

## 1. How to read this document

Every capability lists evidence (source IDs), whether it is feasible for the hackathon MVP, and a fallback. "Feasible" means "documented and plausible", not "tested": no code has been written, and **no AR claim has been verified on a device**. Facts that could not be confirmed are marked *(unverified)*.

## 2. Apple platform

### 2.1 Versions and the local toolchain

| Item | Finding | Source |
|---|---|---|
| Latest stable Xcode | Xcode 27.2 (2026-10-29), Swift 6.4; Xcode 27.3 in beta | APL-01, APL-03 |
| Xcode 27 requirements | macOS Tahoe 26.6 or later, Apple silicon; on-device debugging iOS 17+; deployment targets iOS 15–27 | APL-01, APL-02 |
| Latest iOS | iOS 27.2.1 (2026-11-09); iOS 27 released 2026-09-14 | APL-03 |
| iOS 27 devices | iPhone 11 and later, SE (2nd/3rd gen) — **iPhone 13 supported** | APL-05 |
| App Store upload rules | Since 2026-04-28: built with Xcode 26+ / iOS 26 SDK. From April 2027: iOS 27 SDK and target iOS 15+ | APL-04 |
| iOS 27 SDK rules | Launch screen entry and scene-based life cycle required when building with the iOS 27 SDK | APL-06 |
| **Local Mac (inspected)** | macOS 26.5.1, Apple M4, 16 GB; **Xcode 26.4** (iOS 26.4 SDK, Swift 6.3); iOS 26.4 simulator only | local inspection |
| **Team device (inspected)** | One paired **iPhone 13 (no LiDAR)**, not connected during planning; it reported iOS 26.6 when last connected in June 2026; current version unknown | local inspection, APL research |
| Xcode 26.4 → iOS 27 device | **Not supported by Apple** ("Xcode doesn't support running apps on platforms that were released after that version of Xcode"). Installing sometimes works but debugging breaks; Apple's own release notes mention an Address Sanitizer issue in that setup | APL-07, APL-02 |

**Consequence (blocking risk R1):** before the event, check the iPhone's iOS version. If it is iOS 26.x, Xcode 26.4 works (keep automatic updates off until after the demo). If it is iOS 27.x, update the Mac to macOS 26.6.x and install Xcode 27.2 alongside 26.4, or use a different Mac. Fallback: archive and install as an .ipa/TestFlight build (TestFlight needs a paid membership). See [ADR-009](17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices).

### 2.2 ARKit

| Capability | Evidence | iPhone 13 (Tier B) | LiDAR (Tier A) |
|---|---|---|---|
| World tracking, plane detection (horizontal/vertical), plane classification (A12+) | APL-08 | ✓ | ✓ |
| `ARRaycastQuery(origin:direction:allowing:alignment:)` + `ARSession.raycast` — arbitrary rays (iOS 13) | APL-08 | ✓ | ✓ |
| `.estimatedPlane` | Hits estimated feature points; featureless surfaces (white walls, glass) are hit only with a mesh, which needs LiDAR | Weaker | ✓ |
| `sceneDepth` / `smoothedSceneDepth` (z-depth in metres + confidence map) | APL-09 | ✗ | ✓ |
| Scene reconstruction (mesh), mesh classification incl. `.door` | APL-09 | ✗ | ✓ |
| `capturedImage` in sensor landscape orientation; intrinsics in pixels of `imageResolution`; camera +y up, z out of the screen | APL-10 | ✓ | ✓ |
| iOS 27: `viewRotationAngle` APIs; orientation-based display/projection calls deprecated in 27.0 | APL-10 | n/a with Xcode 26.4 | — |
| `ARWorldMap` save/restore; relocalises only in the same environment | APL-11, PAN-40 | ✓ (same device/venue) | ✓ |
| Geo anchors (`ARGeoTrackingConfiguration`) | Outdoor, A12+, coverage "over 20 countries" without a city list; Look Around lists no Turkish city → **Türkiye likely unavailable** *(check with `checkAvailability`)* | APL-12, APL-20 | ✗ likely |
| `ARCoachingOverlayView` | APL-08 | ✓ | ✓ |
| AR in the Simulator | Not available | ✗ | ✗ |

### 2.3 RealityKit, SceneKit and accessibility of 3D content

- `ARView` (UIKit, iOS 13+) is **not deprecated** and gives direct `ARSession`/`ARFrame` access [APL-13]. `RealityView` (iOS 18+) can also use an app-owned `ARSession` via `SpatialTrackingSession.run(_:session:arConfiguration:)` [APL-13].
- **SwiftUI attachments (`ViewAttachmentComponent`, `RealityViewAttachments`) are visionOS-only.** On iOS, labels are SwiftUI overlays positioned with `ARView.project(_:)` or `project(point:to:)` [APL-13] — the approach in [09 §3.5](09-spatial-experience.md#35-rendering-and-accessibility-of-markers).
- `AccessibilityComponent` exists for entities on iOS 17+ [APL-13]; how VoiceOver exposes entities on iOS is *untested*, so the findings tray remains the primary accessible interface.
- Mesh occlusion via scene understanding needs reconstructed geometry (LiDAR) [APL-13].
- **SceneKit and `ARSCNView` are deprecated as of iOS 26** ("use RealityKit instead"; WWDC25 called it a soft deprecation, maintenance only) [PAN-17, PAN-18]. No new SceneKit code.
- Non-AR rendering for the panorama viewer: `RealityView` with the `.virtual` camera (iOS 18) or `ARView(cameraMode: .nonAR)` (iOS 13); `MeshResource.generateSphere`, `UnlitMaterial` with face culling [PAN-15, PAN-16, APL-13]. Built-in camera controls are documented for trackpad/mouse, so drag/pinch gestures are ours.
- Native Gaussian-splat rendering in RealityKit: one source reports `GaussianSplatResource`/`GaussianSplatComponent` on iOS 27.0+ [PAN-31]; the iOS 27 release notes describe a splat component "in an upcoming release" [APL-06]. **Conflicting — verify before Phase 07 planning.**

### 2.4 Vision, Core ML, Foundation Models

- Vision (Swift API, iOS 18): `DetectFaceRectanglesRequest`, `DetectHumanRectanglesRequest`, person segmentation, text recognition, `ClassifyImageRequest`. **No door or stairs detector**; Magnifier's Door Detection is not a public API [APL-14, MKT-29].
- Face blurring before upload is feasible on-device (face rectangles + Core Image blur). Apple publishes no recall figures, so it is best-effort [PRV-23].
- Core ML is current; iOS 27 adds Core AI (`.aimodel`) [APL-15]. Not needed in the MVP.
- **Foundation Models:** text-only on iOS 26; image input arrives in iOS 27. Requires Apple Intelligence (iPhone 15 Pro and later) — **not the iPhone 13**. Turkish is a supported language [APL-16]. Not part of the MVP.

### 2.5 RoomPlan and 3D capture

- RoomPlan (iOS 16+) requires LiDAR; outputs walls, doors (open/closed), windows, openings and object categories including stairs and toilet; USD/USDZ export; multi-room since iOS 17. Best for rooms up to ~9×9 m, ≥ 50 lux, scans under 5 minutes; no published accuracy; no ramp, elevator or grab-bar categories [APL-17, PAN-27].
- Object Capture on-device guided capture needs iPhone 12 Pro and later models; Gaussian-splat apps (Scaniverse) work without LiDAR and export SPZ/PLY/USDZ [PAN-28, PAN-29].

### 2.6 MapKit and location

- MapKit for SwiftUI (`Map`, `Marker`, `Annotation`; iOS 17) and `MapSelection`, item detail sheets (iOS 18) [APL-18].
- **Place IDs** (`MKMapItem.identifier`, iOS 18) may be persisted and used as database keys; they are exempt from the storage restriction in the developer licence, but **other Apple Maps data (names, addresses, coordinates) may only be cached temporarily**, may not feed a derived database, and Apple-sourced addresses must be shown with an Apple map [APL-18, APL-19, GEO-18].
- Search throttling (`loadingThrottled`) has no published numeric limit; Maps Server API: 25,000 calls/day per team [APL-18].
- Türkiye coverage: navigation, traffic, satellite and some indoor airport/mall maps; **no Look Around** [APL-20].
- Location: When In Use; reduced accuracy by default is acceptable (`NSLocationDefaultAccuracyReduced`); offer manual entry if declined [APL-21].

### 2.7 App Store, privacy and accessibility requirements

Guideline 5.1.2(i) requires clear disclosure and explicit permission before sharing personal data with third-party AI (added 2025-11-13); 2.5.14 requires a visible indication while recording; 5.1.1(v) in-app account deletion when accounts exist; 5.1.3(ii) no personal health information in iCloud; 1.2 user-generated-content safeguards; privacy manifest (UserDefaults is a required-reason API); Accessibility Nutrition Labels are voluntary for now and cover nine features [APL-22, APL-23, PRV-31]. HIG default control size 44×44 pt [APL-24]. `XCUIApplication.performAccessibilityAudit` (iOS 17+) for automated audits [APL-24].

### 2.8 Tooling

Swift OpenAPI Generator 1.14.4 supports OpenAPI 3.0.3 and 3.1 (no `securitySchemes`; auth via middleware) [APL-25, GEO-27]. Swift Testing ships with current Xcode. SwiftData is not needed in the MVP; note that storing `MKMapItem.Identifier` directly in SwiftData needs care (store the string) [APL-26].

## 3. On-device detection models and datasets

| Option | Classes relevant to us | Licence | Feasible in one day? |
|---|---|---|---|
| Apple Vision | none for stairs/ramps/doors | Platform | — |
| Open Images V7 | Stairs, Door, Door handle, Bench, Wheelchair, Toilet; **no** Ramp, Handrail, Curb, Elevator | Annotations CC BY 4.0; images listed CC BY 2.0 | No (training needed) |
| COCO | bench, chair, toilet only | CC BY 4.0 annotations | No |
| ADE20K | stairs, step, door, railing, bannister, escalator | Images non-commercial | No (licence) |
| Mapillary Vistas | curb, curb cut | CC BY-NC-SA | No (licence) |
| Image Dataset of Accessibility Barriers (Zenodo) | steps, stairs, ramps (143), grab bars | CC BY 4.0 | Candidate for Phase 07 |
| YOLO-World / Ultralytics | open vocabulary; fast Core ML results on iPhone reported | GPL-3.0 / AGPL-3.0 or paid licence | Licence blocks closed-source use without purchase |
| OWLv2, Grounding DINO, Florence-2 | open vocabulary | Apache-2.0 / Apache-2.0 / MIT | No iPhone benchmarks; low zero-shot accuracy on unusual domains |
| RF-DETR, Create ML | train our own | Apache-2.0 / Apple | Needs labelled data |

Sources: AI-41, AI-47–AI-58. **Conclusion:** no on-device detector is usable in the hackathon. Detection is cloud-based and user-confirmed; on-device work is limited to keyframe handling and privacy pre-processing. A licence-clean on-device model is a Phase 07 study.

## 4. Multimodal AI providers

### 4.1 Comparison (prices per 1 M tokens, standard tier, as published 2026-11-27)

| Provider | Candidate models | Image tokens for 1024×768 | Native localisation | Structured output | Data use and retention (API) | EU option | Türkiye |
|---|---|---|---|---|---|---|---|
| **Google Gemini** | `gemini-4-hydrogen` $1.50/$7.50; `gemini-3.5-flash-lite` $0.30/$2.50; `gemini-3.1-flash-lite` $0.25/$1.50 | ≈ 1,000–1,120 (resolution setting) | **Trained detection: `box_2d` = [ymin, xmin, ymax, xmax] on 0–1000** (spot-checked) | JSON Schema; some keywords silently stripped | **Free tier: used to improve products, human review — do not send personal data.** Paid: not used; abuse logs 55 days; project logging on by default for new projects (can be turned off) | Vertex AI `eu` endpoint (+10 %); ZDR achievable on Vertex | Listed; TRY billing |
| **Anthropic Claude** | `claude-haiku-5-5` $0.10/$0.50; `claude-sonnet-5-5` $2/$10; `claude-opus-5-5` $4/$20 | 1,036 (⌈w/28⌉×⌈h/28⌉) | Boxes/points in **absolute pixels** of the processed image; normalised 0–1000 "does not work well"; `oversized_image: "error"` prevents silent resizing (spot-checked) | Grammar-constrained; no numeric bounds/`maxItems` | Not used for training; deletion within 30 days (two Anthropic pages differ in detail); ZDR via sales | First-party: `us`/`global` only | Listed |
| **OpenAI** | `gpt-6-luna` $0.10/$0.50; `gpt-6.1-terra` $1/$5; `gpt-6.2-sol` $2/$10 | ≈ 922 (patch formula; multiplier for 6.x undocumented) | **No documented boxes**; docs say models "struggle with tasks requiring precise spatial localization" | Strict JSON Schema subset | Not used for training; abuse logs ≤ 30 days; ZDR by approval | EU region (eligible orgs, +10 %) | Listed |

Sources: AI-01–AI-35, PRV-20–PRV-22.

### 4.2 Cost per keyframe analysis

Assumption: one 1024×768 JPEG + 1,500 text tokens in + 800 tokens out (thinking tokens counted as output), standard tier, no caching.

| Model | $/analysis | 200/month | 2,000/month | 50,000/month |
|---|---|---|---|---|
| `claude-haiku-5-5` | 0.00065 | 0.13 | 1.31 | 32.68 |
| `gpt-6-luna` | 0.00064 | 0.13 | 1.28 | 32.11 |
| `gemini-3.1-flash-lite` | 0.00186 | 0.37 | 3.71 | 92.75 |
| `gemini-3.5-flash-lite` | 0.00279 | 0.56 | 5.57 | 139.30 |
| `gemini-4-hydrogen` | 0.00993 | 1.99 | 19.86 | 496.50 |
| `claude-sonnet-5-5` | 0.01307 | 2.61 | 26.14 | 653.60 |

Worked example (`gemini-4-hydrogen`): (1,120 + 1,500) × $1.50/M + 800 × $7.50/M = $0.00393 + $0.00600 = $0.00993. Thinking effort is the largest swing factor: Hydrogen defaults to high thinking, so set it low and measure. Prices change often; pin model IDs and re-check before the pilot.

### 4.3 Reliability evidence

- No study tests late-2026 models on stairs, ramps or thresholds in phone frames; we need our own labelled set ([11 §6](11-testing-and-evaluation.md#6-ai-evaluation-dataset-and-metrics)).
- VLMs cannot be trusted with measurements: calibrated errors of about ±1 m for sidewalk width and several degrees of slope [AI-40].
- Grounding benchmarks put recent Gemini models ahead of other VLMs, but VLM boxes are looser than specialist detectors [AI-42, AI-43]; open-weight VLMs are near chance on obstacles [AI-39].
- Specialist models work well in their domain (RampNet AP ≈ 0.92 on panoramas) but do not transfer to our frames [AI-38]. RASSAR (live AR + YOLO + LiDAR with user confirmation) reached precision/recall 0.79/0.73 with participant scans [MKT-43].
- Prompt injection through printed text is real (27–29 % hijack rate in a robotics study; masking text stopped it) [AI-45]; mitigations are in [07 §5](07-api-and-ai-contracts.md#5-keyframe-analysis-contract).

### 4.4 Recommendation

**MVP: Gemini, `gemini-4-hydrogen`** (low thinking, high image resolution, paid tier, project logging off), with a day-one A/B against `gemini-3.5-flash-lite` on ~20–30 campus frames; switch if boxes are comparable (≈ 3.6× cheaper). **Fallback: `claude-haiku-5-5`** with pre-sized images and pixel boxes normalised in the adapter. Reason: localisation quality matters most for automatic anchoring, and Gemini is the only provider with a trained, documented box format. Pilot: Vertex AI `eu` endpoint with caching disabled and a KVKK transfer mechanism in place ([10 §2](10-security-privacy-and-trust.md#2-legal-context-summary-not-legal-advice)). Decision: [ADR-005](17-decisions-and-open-questions.md#adr-005--ai-provider-for-the-mvp-behind-an-abstraction). **Founder decision 2026-11-27:** the hackathon runs on `gemini-3.5-flash-lite` (paid Developer API key); Hydrogen remains a config option.

## 5. Backend, data and infrastructure

| Component | Finding | Source | Recommendation |
|---|---|---|---|
| Node.js | Node 26 LTS since 2026-10-28; Node 24 in maintenance LTS (EOL 2028-04-30); from Node 27, one major per year, all LTS | GEO-19 | Node 26 in images/CI; local Node 24.22 acceptable for the hackathon |
| NestJS | v12 (latest 12.6.x), ESM core, built-in Standard Schema validation (zod 4); Fastify adapter bundles Fastify 5 | GEO-20, GEO-21 | NestJS 12 + Fastify |
| OpenAPI tooling | `@nestjs/swagger` emits OpenAPI 3.0.0 by default; `nestjs-zod` does not support NestJS 12 yet | GEO-26, GEO-28 | OpenAPI 3.0.3 export; built-in validation |
| Prisma | npm `latest` points to **Prisma 8 RC** (TypeScript rewrite, new contract file, PostGIS via an extension); Prisma 7.10.1 is the latest stable and needs `Unsupported` columns + raw SQL for geometry; the 7→8 converter rejects PostGIS schemas | GEO-22, GEO-23 | **Not recommended now** (risk of two migrations) |
| Drizzle | 0.45.x stable with `geometry()` columns and GiST indexes; 1.0 still RC | GEO-24 | **Recommended**: pin 0.45.x; spatial SQL in one repository module |
| Kysely | 0.29.x, SQL-first | GEO-25 | Alternative |
| PostgreSQL / PostGIS | PostgreSQL 19 released 2026-11-19; PostGIS 3.7.0 (PG 14–19) | GEO-29, GEO-30 | PostgreSQL 18 + PostGIS 3.7 (mature, widely hosted) |
| PostGIS Docker | `postgis/postgis` images are **amd64 only**; emulation on Apple Silicon reported unstable; Homebrew `postgis` 3.7 builds against PostgreSQL 18/19 | GEO-31, GEO-32 | `postgres:18` + PGDG PostGIS package on port 5433, or Homebrew `postgresql@18` + `postgis` on 5433; do not touch the existing PostgreSQL 17 on 5432 |
| Jobs | BullMQ 6.7 supports Redis, Valkey, Dragonfly **and an optional PostgreSQL backend**; Redis 8 offers AGPL; Valkey is BSD | GEO-33, GEO-34 | No queue in MVP; Phase 06: BullMQ on PostgreSQL or Valkey |
| Object storage | R2: $0.015/GB-month, free egress, free tier 10 GB; presigned URLs only on the S3 endpoint, up to 7 days | GEO-35 | R2 private bucket |
| Local S3 | **MinIO repository archived (2026-04)**, Docker images gone; LocalStack now needs an auth token (Hobby non-commercial) | GEO-36, GEO-37 | Filesystem adapter; SeaweedFS `weed mini` for S3 tests |
| Images | sharp strips all metadata by default; `autoOrient` to keep orientation; prebuilt binaries **cannot read HEIC**; `limitInputPixels` guard | GEO-38, PRV-24 | App uploads JPEG; sharp re-encode with autoOrient |
| Hosting | No reviewed provider has a Türkiye region; Fly.io Frankfurt ~$7.73/month (1 GB), Neon free tier with PostGIS, Render $7 + $6 | GEO-40–GEO-44 | Hackathon: laptop + tunnel or Fly + Neon; pilot: Frankfurt |
| Demo networking | Cloudflare quick tunnel: no account, HTTPS, testing only, no Server-Sent Events; ATS on iOS 17+ refuses raw IP addresses by default | GEO-45, GEO-46 | Tunnel or deployed URL; never LAN IP in the demo |

## 6. Panoramas, 3D and persistent anchors

**Capture.** iPhones have no spherical-capture API; Pano mode produces a partial band (up to ~240°), not a sphere [PAN-01, PAN-02, PAN-03]. A third-party app (Teleport) claims spherical capture from 16 shots, but its export format is unpublished [PAN-04]. Real 360° needs a camera such as Insta360 X5/X6 or RICOH THETA X (in-camera stitching to equirectangular JPEG) [PAN-10–PAN-14]. Google's standalone Street View app closed in 2023; indoor imagery for Google goes in as photo spheres (≥ 7.5 MP, 2:1) [PAN-05–PAN-09].

**Viewer.** RealityKit `RealityView` (`.virtual` camera, iOS 18) with an inside-out sphere and `UnlitMaterial`; SwiftUI overlay hotspots via projection; no SceneKit [PAN-15–PAN-18]. Open-source Swift viewers are SceneKit-based and lack hotspots [PAN-19]. The A15 supports 16,384-px textures; we default to 4096 × 2048 (32 MiB decoded) [PAN-20]. Core Motion: `CMMotionManager.authorizationStatus` is new in iOS 27.2 — test the gyro option on device and add `NSMotionUsageDescription` [PAN-21]. Pannellum (MIT, maintained) in a web view is an emergency fallback only, because the founder requires a native app [PAN-22].

**Tour data models.** Pannellum and Photo Sphere Viewer (scenes, yaw/pitch hotspots, links with target view), Street View connections and levels [PAN-08, PAN-22, PAN-24]. Our model in [06 §4.8](06-data-model.md#48-tours-accessview) covers these and links hotspots to observation records, which none of the tour tools do.

**Indoor standards.** IMDF 1.0 (OGC Community Standard, 2021): relationships (elevator, escalator, ramp, stairs, traversal) and unit/accessibility categories; OpenSidewalks v0.3 (2026): pedestrian graph with incline, width, surface, step count, kerb; GTFS `pathways.txt`: modes, bidirectionality, length, traversal time, stair count, max slope, min width; IndoorGML: cell graphs [PAN-35–PAN-39]. We borrow GTFS's edge shape and IMDF's categories for future export.

**3D twin.** RoomPlan = semantic geometry (LiDAR); splats = appearance (no LiDAR needed); neither publishes measurement accuracy [PAN-27–PAN-34].

**Persistent anchors.** `ARWorldMap` is shareable but relocalises only in the same environment [PAN-40]. ARCore Geospatial uses Street View-based VPS and is unlikely to work indoors; Cloud Anchors last 24 h with an API key; Niantic Spatial Localize offers indoor/outdoor VPS with private maps at a credit cost [PAN-41–PAN-43]. None is needed for the MVP; all are Phase 07 evaluations.

## 7. Maps and place data

- **OpenStreetMap:** `wheelchair=yes/limited/no` (limited = one step ≤ 7 cm), `toilets:wheelchair`, `entrance`, `door`, `automatic_door`, `width`, `step_count`, `kerb`, `incline`, `surface`, `smoothness`, `handrail`, `ramp:wheelchair`, `highway=elevator` [GEO-01]. Türkiye has only ~15,300 objects with `wheelchair=*` [GEO-03]; values are noisy and partly subjective [GEO-01, GEO-02].
- **ODbL:** public use of a merged database requires share-alike; keep OSM data in a separate schema, reference by ID, never copy OSM values into our observations; attribution "© OpenStreetMap contributors" must be visible [GEO-05–GEO-07].
- **Public OSM services:** Nominatim ≤ 1 request/s and no autocomplete; Overpass ≤ 10,000 queries/day total and commercial use should self-host; use a one-time extract (Geofabrik Türkiye, clipped) for the campus [GEO-08–GEO-11].
- **Turkish open data:** İBB and İzmir publish under CC BY 4.0-style licences (İBB requires attribution), but the relevant datasets are about charging points for powered wheelchairs and elevator counts, not place accessibility; no official national accessibility map dataset was found [GEO-12–GEO-16].
- **New regulation to review:** the *Coğrafi Veri İzinleri Yönetmeliği* (Resmî Gazete 33400, 2026-10-14) requires permits for some commercial geodata collection and sharing; whether it applies to crowdsourced accessibility observations needs legal review [GEO-17].

## 8. Feasibility summary

| Capability | Evidence | Dependencies | Device requirement | Known limitations | MVP feasibility | Long-term approach | Fallback |
|---|---|---|---|---|---|---|---|
| Live AR camera + tracking states | APL-08 | ARKit, Xcode/device match | ARKit device (A12+ for classification) | No Simulator AR | **High** | Same | Photo mode |
| Keyframe → cloud analysis | AI-*, 07 | Provider key (paid), backend | Any | Seconds of latency; costs; privacy | **High** | Async jobs, evaluation loop | Manual entry; labelled recorded result |
| Automatic anchoring from region hints | APL-08–10, AI-14 | Box quality, planes | Better with LiDAR | Misses on blank walls/glass without LiDAR; loose boxes | **Medium** | Depth on LiDAR, better models, on-device detection | Tap-to-place / Place at centre |
| AR measurement | AI-40, PAN-27 | Validation study | LiDAR preferred | Unvalidated accuracy | Low (not in MVP) | Phase 07 study | Tape measure entries |
| Map with app-owned places | APL-18, APL-19 | MapKit, backend | Any | MapKit data not storable except Place IDs | **High** | Same | List view |
| Personal suitability engine | 08 | Engine package | Any | Evidence coverage limits results | **High** | Graph chains | — |
| Photo walkthrough | PAN-01 | Venue permission | Any iPhone | Not immersive | **High** | 360° | Text tour |
| 360° tour | PAN-10–22 | 360° camera or verified spherical app | Viewer: iOS 18 | Capture equipment; texture memory | Medium (P1) | Capture at scale, tiles | Photo walkthrough |
| 3D twin | PAN-27–34 | LiDAR or splat capture | Varies | Accuracy unknown | Low | Phase 07 | Tours |
| Persistent / cross-device anchors | PAN-40–43 | VPS or world maps | Varies | Indoor coverage | Low | Phase 07 | List/tour views |
| On-device face blur | APL-14, PRV-23 | Vision | Any | No recall figures | Medium (P1) | Server-side second pass | Contributor attestation; no people in frame |
| On-device detection | §3 | Licensed data/model | — | Licences, accuracy | Not feasible in MVP | Phase 07 | Cloud analysis |

## 9. Open technical questions

Tracked in [17 §4](17-decisions-and-open-questions.md#4-open-questions-and-validation-backlog): current iOS version on the team iPhone (Q-TEC-01); paid Apple Developer membership (Q-TEC-02); whether a LiDAR iPhone can be borrowed (Q-TEC-03); Gemini Hydrogen vs Flash-Lite box quality on our frames (Q-AI-01); whether `CMMotionManager` prompts in iOS 27.2 (Q-TEC-04); the RealityKit splat availability conflict (Q-TEC-05); whether a 360° camera is available (Q-DATA-01).
