# 09 — Spatial Experience: AR Anchoring, Capture and Tours

> **Status:** proposed specification (planning, not implemented or device-tested) · **Last updated:** 2026-11-27
> **Owns:** device tiers, the live AR pipeline, keyframe capture, region-hint-to-anchor maths, anchor lifecycle and persistence, photo mode, AccessView tours (photo walkthrough, 360°, 3D), tour authoring and asset pipeline, indoor data precedents, AR measurement.
> **Related:** [03 Feasibility](03-technical-feasibility.md) (evidence for platform capabilities) · [06 Data model §6](06-data-model.md#6-coordinate-systems) (coordinate systems) · [07 API §5](07-api-and-ai-contracts.md#5-keyframe-analysis-contract) (analysis contract) · [11 §5](11-testing-and-evaluation.md#5-real-device-ar-protocol) (device protocol).

---

## 1. Honesty rules for spatial features

1. **Rendering is real-time; meaning is asynchronous.** ARKit tracks and RealityKit renders at display rate on the device. Semantic analysis happens on selected keyframes in the cloud and takes seconds. We never present cloud inference as per-frame or instant.
2. **No fabricated geometry.** A marker is anchored automatically only when a depth sample or raycast from the keyframe's own pose hits real geometry under normal tracking. Otherwise the user places it, and the app says so.
3. **No precision claims.** Anchors are approximate; we do not claim centimetre accuracy. Placement quality is measured with the protocol in [11 §5](11-testing-and-evaluation.md#5-real-device-ar-protocol) before any number is quoted.
4. **Session-local means session-local.** Anchors from one AR session are not reused in another session or on another device unless a validated relocalisation method is in place ([§4](#4-anchor-lifecycle-and-persistence)).
5. **Tours show what was captured.** Photo walkthroughs are labelled as such; generated or synthetic interiors are never presented as real venues.

## 2. Device tiers

| Tier | Detection at runtime | Capabilities used | Not available |
|---|---|---|---|
| **A — AR + LiDAR** | `ARWorldTrackingConfiguration.isSupported` and `supportsFrameSemantics(.sceneDepth)` / `supportsSceneReconstruction(.mesh)` | World tracking, planes, scene depth for region-to-3D, mesh-based occlusion, best raycasts | — |
| **B — AR without LiDAR** (the team's iPhone 13) | `ARWorldTrackingConfiguration.isSupported` only | World tracking, plane detection, raycasts against estimated and detected planes | Scene depth, mesh, mesh occlusion; placement on surfaces ARKit has not yet detected is weaker |
| **C — Photo only** | AR unsupported, camera denied for AR, or user choice | Photo capture or library pick, analysis, 2D evidence overlays | Any world anchoring |
| **Development — Simulator** | No ARKit world tracking | Photo mode with fixture images and the fixture provider | Everything spatial; never used to claim AR works |

Device lists (which iPhones have LiDAR, which run the current iOS) and the minimum deployment target are in [03 §2](03-technical-feasibility.md#2-apple-platform).

**Team devices (2026-11-27, [ADR-009](17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices)):** iPhone 18 Pro Max — Tier A, **preferred demo device**; iPhone 13 — Tier B, **backup demo device**; iPhone 15 — Tier B. Tier A only improves placement (depth sampling, mesh occlusion); the demo flow must also pass on the Tier B backup, so it is rehearsed on both.

## 3. Live AR pipeline

```mermaid
flowchart LR
  subgraph Device [iPhone — real time]
    S[ARSession<br/>world tracking] --> R[RealityKit render<br/>markers & occlusion]
    S --> K[Keyframe capture on tap<br/>image + pose + intrinsics<br/>+ depth if LiDAR]
    K --> P[Orient, downscale, JPEG<br/>no metadata]
    A[Anchor resolver<br/>keyframe pose → ray →<br/>depth or raycast] --> R
    T[Tap-to-place] --> R
  end
  subgraph Cloud [Backend — seconds]
    API[POST /scans/:id/frames] --> AI[Provider adapter<br/>structured output]
    AI --> V[Validate & map<br/>to canonical schema]
  end
  P --> API
  V -->|region hints + codes| A
  A -->|no hit / stale| T
```

### 3.1 Session configuration

- `ARWorldTrackingConfiguration` with plane detection `[.horizontal, .vertical]`.
- Tier A adds `frameSemantics = [.sceneDepth]` and `sceneReconstruction = .mesh`, and enables mesh occlusion in RealityKit.
- `ARCoachingOverlayView` (goal: tracking) is shown while tracking is limited.
- The host view is RealityKit's `ARView` wrapped for SwiftUI, because the app needs direct access to `ARSession` and `ARFrame` (captured image, intrinsics, depth) for keyframes. The alternative (`RealityView` with spatial tracking) is assessed in [03 §2](03-technical-feasibility.md#2-apple-platform); the anchoring maths below is the same either way.
- A **session epoch** counter increments whenever the session is reset, interrupted, or enters `limited(.relocalizing)`. Every keyframe records the epoch at capture.

### 3.2 Keyframe capture

On **Analyze** (MVP: user-triggered only):

1. Check tracking is `normal`. If not, analysis still runs (photo-style), but the result is flagged "no automatic placement".
2. From the current `ARFrame`, **copy immediately**: `camera.transform` (4×4), `camera.intrinsics` (3×3), `camera.imageResolution`, `timestamp`, tracking state, epoch, and on Tier A the `sceneDepth` depth and confidence buffers (copied, about 256 × 192). Do **not** keep a reference to the `ARFrame`: holding frames starves ARKit of buffers and degrades tracking.
3. Convert `capturedImage` (sensor orientation, landscape) to an upright image for the current interface orientation (portrait: rotate 90° clockwise), downscale to ≤ 1536 px on the long edge, encode JPEG (quality ≈ 0.8). The encoder writes no EXIF or GPS metadata.
4. P1: blur faces detected on the device before encoding ([10 §6](10-security-privacy-and-trust.md#6-image-privacy-and-redaction)).
5. Keep a `KeyframeContext` in memory for up to 60 s: `frameId`, pose, intrinsics, sensor size, orientation transform, scale factor, epoch, optional depth, the thumbnail. It is discarded after placement or on timeout.

All of this runs off the main thread in an actor; the camera feed never pauses.

### 3.3 From a region hint to a world anchor

Input: a normalised box `[x0, y0, x1, y1]` in the uploaded upright image ([06 §6](06-data-model.md#6-coordinate-systems)).

1. **Back to sensor pixels.** Apply the inverse of the exact transform used in step 3.2 (rotation, then scale). Implement it once as a tested helper rather than with ad-hoc formulas; for a portrait upload rotated 90° clockwise, a normalised upright point `(xu, yu)` maps to sensor pixel `(yu · Ws, (1 − xu) · Hs)`.
2. **Sample points.** Take a 3 × 3 grid over the central 60 % of the box (floor-level features such as steps and curbs bias the grid toward the lower half of the box).
3. **Ray from the keyframe camera.** For a sensor pixel `(u, v)` with intrinsics `fx, fy, cx, cy`, the camera-space direction is `d = ((u − cx)/fx, −(v − cy)/fy, −1)` (ARKit camera space: +x right, +y up, −z forward; image y grows downward). World origin `o = T_kf · (0,0,0,1)`; world direction `D = normalize(R_kf · d)`, using the **keyframe's** transform `T_kf`, not the current camera.
4. **Tier A (depth):** read depth `z` at `(u, v)` scaled to the depth map; accept only medium/high confidence; camera point `p = (d.x · z, d.y · z, −z)`; world point `T_kf · p`.
5. **Tier B (raycast):** `session.raycast(ARRaycastQuery(origin: o, direction: D, allowing: .estimatedPlane, alignment: .any))`, falling back to existing plane geometry; take the nearest hit.
6. **Aggregate and validate:** median of the successful samples; reject if fewer than 3 of 9 samples hit, if their spread exceeds 1 m, if the distance is outside 0.3–8 m, or if the point re-projected into the keyframe camera falls outside the box.
7. **Anchor:** add an `ARAnchor(name: observationId, transform:)` to the session so that ARKit can refine it as its map improves, and attach a RealityKit marker entity to it.
8. **Otherwise** the finding stays "Not placed" and offers tap-to-place: a raycast from the tapped screen point (or the screen centre for "Place at centre") in the **current** frame.

The placement method (`auto_depth`, `auto_raycast`, `user_tap`) is recorded for evaluation ([06 §4.5](06-data-model.md#45-spatial-anchors-diagnostic-in-the-mvp)).

### 3.4 Staleness, latency and motion

Because the ray uses the keyframe's stored pose in ARKit's world frame, the device can move freely while the server works; the result still lands where the feature was. Automatic placement is skipped (and tap-to-place offered) when:

- the epoch changed since capture (reset, interruption, relocalisation);
- tracking was not `normal` at capture;
- the response arrived more than 60 s after capture;
- the user has left Lens (results stay in the findings tray and on the server).

Requests are cancelled when the user leaves Lens; a late response is still stored server-side as a private suggestion.

### 3.5 Rendering and accessibility of markers

- **3D marker** (RealityKit): a small, unobtrusive anchored shape at the feature, occluded by the LiDAR mesh on Tier A.
- **Label** (SwiftUI overlay): positioned each frame (throttled to about 30 Hz) by projecting the anchor's world position into the view; hidden when the anchor is behind the camera or off-screen. Labels are ordinary SwiftUI accessibility elements (feature, key attribute, state), which keeps AR content usable with VoiceOver, unlike text drawn inside the 3D scene.
- **Deduplication:** a new finding of the same feature type within 0.75 m of an existing marker merges into it (both evidence frames kept).
- **Limits:** at most 20 markers per session; markers more than 10 m away fade; rejected findings are removed.

### 3.6 Throttling, battery, heat (for the P2 automatic mode)

The MVP analyses only on tap. The later automatic mode ([02 FR-LENS-11](02-product-requirements.md#41-accesslens-ar-lens)) must: keep one request in flight (drop, do not queue, new candidates); wait at least 3–5 s between requests; send only when the scene changed (camera moved > 0.5 m or turned > 20°, or a cheap thumbnail difference exceeds a threshold); stop when `ProcessInfo.thermalState` is `serious` or `critical`, in Low Power Mode, or when daily caps are reached; and pause entirely when the app is backgrounded.

### 3.7 Safety behaviour

- First-use statement and an always-available safety note ([10 §8](10-security-privacy-and-trust.md#8-safety-boundary)).
- If the camera's translational speed suggests walking (for example > 0.8 m/s for several seconds), show "Stop moving while scanning" and disable Analyze until the device is steadier.
- No audio or haptic "all clear" signals exist anywhere in the product.

## 4. Anchor lifecycle and persistence

| Stage | MVP behaviour | Later |
|---|---|---|
| Within a session | ARKit anchors, refined by ARKit; markers removed on rejection | — |
| After the session | Not restored. The observation keeps its place, checkpoint and evidence image; the session transform is stored only for evaluation | Phase 07: same-device relocalisation with `ARWorldMap`, only after the [11 §5](11-testing-and-evaluation.md#5-real-device-ar-protocol) protocol shows acceptable results at the pilot venue |
| Across devices | Not supported | Phase 07: evaluate visual positioning services and the venue local frame ([03 §6](03-technical-feasibility.md#6-panoramas-3d-and-persistent-anchors)); GPS alone cannot place indoor anchors |
| Outdoors with geo anchors | Not used (availability by region is limited; see 03) | Re-evaluate if the pilot city becomes supported |

Showing another user's published observations in AR (for example, markers appearing at a previously mapped entrance) therefore needs Phase 07 persistence. In the MVP, previously published observations for the current place are shown in the findings tray, not as world markers.

## 5. Photo mode (Tier C and fallback)

- Capture with the camera or pick from the photo library (the picker needs no full-library permission).
- The same upload, analysis and review flow; boxes are drawn on the 2D image; no world anchors.
- Used automatically when AR is unsupported, when the user prefers it, and on the Simulator for development (with fixture images).

## 6. AccessView: tours

### 6.1 Three tiers, three labels

| Tier | What it is | Capture requirement | User-facing label | Hackathon |
|---|---|---|---|---|
| **Photo walkthrough** | Connected flat photos; tap-to-move; hotspots at image coordinates | Any iPhone (ultra-wide lens recommended indoors) | "Photo walkthrough" | **P0** — one real pilot venue, ≥ 3 stops |
| **360° tour** | Equirectangular panoramas in a spherical viewer; yaw/pitch hotspots and links | A 360° camera or another genuine spherical capture method (options in [03 §6](03-technical-feasibility.md#6-panoramas-3d-and-persistent-anchors)) | "360° tour" | **P1** — only if spherical images can be captured lawfully on the day |
| **3D twin** | Navigable reconstructed scene with 3D annotations | LiDAR scanning, photogrammetry or splats, plus validation | "3D model (captured <date>, <method>)" | P2 — Phase 07 |

All tiers share the same model: `tours` → `tour_nodes` → `tour_links` + `hotspots` → `observations` ([06 §4.8](06-data-model.md#48-tours-accessview)).

### 6.2 Viewers

- **Photo walkthrough (SwiftUI):** the node image is fitted to the screen; hotspot and link positions are converted from normalised image coordinates to view coordinates using the fitted image rectangle (recomputed on rotation and Dynamic Type layout changes). Links also appear as labelled buttons in a bottom bar, so movement never depends on finding an in-image arrow.
- **360° viewer:** an inverted sphere textured with the equirectangular image, a perspective camera at the centre, drag-to-look and pinch-to-zoom, optional CoreMotion gyro, and Look left/right buttons. The rendering technology choice (RealityKit or SceneKit) and texture-size limits are decided from evidence in [03 §6](03-technical-feasibility.md#6-panoramas-3d-and-persistent-anchors). A hotspot at `(yaw, pitch)` sits in direction `(cos p · sin y, sin p, −cos p · cos y)` in a −z-forward frame; a world direction maps back with `yaw = atan2(x, −z)`, `pitch = asin(y)`.
- **Transitions:** cross-fade between nodes (instant cut with Reduce Motion). When a link's yaw is known, the next node opens facing the direction of travel when its `north_offset_deg` allows that to be computed.
- **Text tour:** each node's caption, hotspots (feature, key facts, tier, date) and exits as an accessible list ([04 §5.8](04-ux-and-design-system.md#58-tour-viewer-accessview)).

### 6.3 Capture and authoring workflow

1. **Permission first:** written or recorded permission from the venue (for the campus: the responsible faculty or facilities office). Recorded in `tours.capture_permission`.
2. **Plan stops:** entrance → lobby → corridor → elevator → destination room → accessible restroom door (never inside an occupied restroom).
3. **Capture:** no identifiable people (wait, or blur), consistent height (≈ 1.2–1.5 m), daylight where possible; for 360°, hide or patch the tripod (nadir).
4. **Link** each stop to its checkpoint and make sure the observations shown as hotspots are published first.
5. **Author** (hackathon): a tour manifest in `accesslens-backend/seed/pilot/tours/<venue>.json` (nodes, captions, image files, links with anchors, hotspots referencing observation IDs) is loaded through the authoring API by a seed script under a contributor account, so provenance stays real. A hidden debug mode in the viewer reports the normalised coordinates of a tap to fill in anchors. In-app authoring is Phase 06.
6. **Publish** after a final check: hotspots point to published observations; labels and captions present in both languages.

### 6.4 Tour links are not traversability evidence

A link between two photos only means "the photographer went from here to there". It does not show that a wheelchair, walker or stroller can make the same trip. Traversability comes only from observations on the corresponding `checkpoint_connections` ([06 §4.3](06-data-model.md#43-checkpoints-and-connections-accesschain)). The tour UI never colours links by suitability unless such evidence exists.

### 6.5 Asset pipeline

| Step | Photo walkthrough | 360° |
|---|---|---|
| Upload | Presigned PUT ([07 §4.8](07-api-and-ai-contracts.md#48-media-uploads-photos-panoramas)) | Same |
| Validation | Type sniffing, size ≤ 10 MB, pixel limit | Type sniffing, size ≤ 25 MB, 2:1 aspect check |
| Processing | Strip metadata, 2048 px display version, 512 px thumbnail | Strip metadata, 4096 × 2048 display version, 1024 × 512 preview; later multi-resolution tiles |
| Privacy | Face check (automatic where available, plus contributor review) | Same; 360° images are more likely to include people |
| Delivery | Signed URLs; CDN in Phase 06 | Same |
| Versioning | Editing a published tour creates a new version | Same |
| Deletion | Deleting a tour deletes its unreferenced media | Same |

## 7. Indoor data precedents

The checkpoint/connection model borrows from established schemas instead of inventing everything (details and sources in [03 §6](03-technical-feasibility.md#6-panoramas-3d-and-persistent-anchors)):

- **GTFS `pathways.txt`** (transit stations): directed or bidirectional pathways between nodes with a mode (walkway, stairs, escalator, elevator…), and optional length, traversal time, stair count, maximum slope and minimum width. Our `checkpoint_connections` follows this shape; the numeric fields come from measurements rather than columns.
- **IMDF** (Apple's Indoor Mapping Data Format): venue → building → level → unit / opening / amenity, as GeoJSON. A future export target for venue maps.
- **OpenSidewalks** (Taskar Center): pedestrian network edges with accessibility attributes (curb ramps, crossings, incline, surface). A precedent for outdoor approach routes.

## 8. Path to a 3D digital twin (Phase 07)

- **RoomPlan** produces a parametric, semantic room model (walls, doors, windows, openings, some object categories) on LiDAR devices. It is useful for floor geometry and door openings, **not** a photorealistic twin.
- **Photorealistic capture** (photogrammetry or Gaussian splats) produces appearance, not semantics; measurements from it need validation.
- The likely long-term combination: RoomPlan-style geometry for structure and measurement candidates + 360° imagery for appearance + our observations as annotations in a venue local frame. Every model is labelled with capture date, device and method; measurements derived from 3D are excluded from the engine until validated against tape measurements.

## 9. AR measurement (Phase 07)

Measuring door widths or ramp slopes with AR (raycast end points; depth on Tier A) is attractive but unvalidated. Before measurements with method `ar_measure_lidar` or `ar_measure` can count in the engine, a field study must compare them with tape and level measurements on ≥ 30 features per tier, report error distributions, and set method-specific uncertainty defaults. Until then, AR measurements are shown as "AR estimate (not used for personal results)".
