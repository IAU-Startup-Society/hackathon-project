# 02 — Research and source register (indoor platform)

Status: desk research only. Accessed 2026-11-28. Target: iPhone 13 (A15, no LiDAR), iOS 18 minimum, built with Xcode 26.4 / iOS 26.4 SDK.

**Evidence levels used in this document**

- **D** = documented by the source, not tested by us. Every claim below is D unless marked otherwise. We ran no code, builds or devices for this research.
- **D-snippet** = seen only in a search-engine summary, because the primary page could not be fetched. Treat these as unverified until someone opens the page.
- **Calc** = our own arithmetic from documented numbers.
- **Unverified** = we could not confirm it from a primary source.

Source IDs (`IP-xx`) point to the register at the end. "Not found" means the fetched page did not mention it. It does not prove the feature is absent.

---

## 1. Outdoor venue discovery: MapKit, Look Around, Google Street View

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 1.1 | `MKLocalSearch` is "a utility object for initiating map-based searches"; you use it "to search for addresses or points of interest on the map". It is available from iOS 6.1. | D | IP-09 |
| 1.2 | `MKLocalSearch.Request` takes `naturalLanguageQuery`, a `region` ("a hint as to where to search"), `resultTypes` and `pointOfInterestFilter`. | D | IP-10 |
| 1.3 | Apple publishes no rate-limit number on the search pages. The error `MKError.Code.loadingThrottled` exists: "data throttling is in effect … can occur if an app makes frequent requests for data over a short period of time." | D | IP-09, IP-11 |
| 1.4 | `MKMapItem.identifier` (iOS 18.0+) "uniquely identifies a place … You can persist an identifier and use it later to recall information about place." | D | IP-12 |
| 1.5 | `MKLookAroundScene` "encapsulates information the framework requires to retrieve and display a specific Look Around location's imagery" (iOS 16+). `MKLookAroundSceneRequest` is created only with `init(coordinate:)` or `init(mapItem:)`. The scene is optional, so it can be nil when no imagery exists. | D | IP-13, IP-14 |
| 1.6 | `LookAroundPreview` (SwiftUI, iOS 17+) is initialised with a scene, plus options for navigation, road labels, POIs and badge. | D | IP-15 |
| 1.7 | None of the Look Around pages documents a way to supply custom or indoor imagery. The only inputs are coordinates or map items. **Conclusion (D, inferred from what the API offers): Look Around shows only Apple's own imagery.** | D (inferred) | IP-13..15 |
| 1.8 | The Street View Publish API is **not deprecated**. The reference shows no service-level deprecation; only one field (`GetPhotoSequenceRequest.view`) is marked deprecated. The API "allows your application to publish 360 photos to Google Maps". | D | IP-16, IP-19 |
| 1.9 | Publish requirements: `StartUpload` says "the photo must be a full 360 horizontally". `CreatePhoto` returns `INVALID_ARGUMENT` "if the uploaded photo is not a 360 photo". | D | IP-19 |
| 1.10 | Publish limits: "default limit of 2000 queries per day. All use is free of charge." Uploads are limited to "maximum file size of 75MB and maximum resolution of 100 megapixels." | D | IP-17 |
| 1.11 | Publish terms: "Images submitted using this API may appear on and be used across Google services including Maps, Search, and YouTube" and on "3rd party sites and apps that use Google services." Imagery published this way becomes public Google content. | D | IP-18 |
| 1.12 | Google's contribution policy: "Do not distribute or post personal information without consent." Faces posted without consent count as personal information. | D | IP-23 |
| 1.13 | The standalone Street View app shut down in March 2023. The in-app notice gave 21 March 2023; one article says 31 March. 360 photos moved to Google Maps, and 360 video to Street View Studio. | D-snippet (secondary press) | IP-20 |
| 1.14 | The Maps **JavaScript** API supports "custom panoramas within the `StreetViewPanorama` object", for example building interiors, through `registerPanoProvider()`. | D | IP-21 |
| 1.15 | The Maps SDK for **iOS** Street View page describes only Google imagery ("coverage … same as … Google Maps for iOS app"). It documents no custom panoramas. | D (not found) | IP-22 |

### Decision for AccessLens

- Use `MKLocalSearch` for outdoor venue discovery and persist `MKMapItem.identifier` (iOS 18) as the venue's external key. Debounce search input and handle `loadingThrottled`.
- Use `LookAroundPreview` only as an optional **outdoor** approach/entrance preview. It cannot host our indoor imagery, so the indoor viewer must be our own.
- Do not publish venue imagery to Google Street View as part of the product. Published imagery becomes public and usable across Google services (IP-18), which conflicts with venue consent and privacy. It also requires full 360° captures (IP-19), so our directional-photo fallback could not go there.
- Google's custom-panorama support is in the web JavaScript API only (IP-21). It is not a fit for the native iOS P0.

---

## 2. Native equirectangular 360° viewer on iOS 18

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 2.1 | WWDC25 session 288: "this year Apple is officially deprecating SceneKit across all platforms … This is a soft deprecation, meaning that existing applications that use SceneKit will continue to work. However, if you're planning a new app or a significant update, SceneKit is not recommended." It also says: "SceneKit is now entering maintenance mode. Apple will only fix critical bugs" and "there's no plan to hard deprecate SceneKit". | D | IP-01 |
| 2.2 | The SceneKit framework page says "SceneKit is deprecated, use RealityKit instead", with the deprecation at iOS 26.0 (introduced in iOS 8.0). `SCNScene.background` is also listed as deprecated in 26.0. Building against the iOS 26.4 SDK should therefore produce deprecation warnings. | D | IP-02 |
| 2.3 | `SCNScene.background` documents a cube map as a skybox. The fetched page does not document 2:1 equirectangular contents. | D (not found) | IP-02 |
| 2.4 | `RealityViewCameraContent` exists on iOS 18.0+ and macOS 15.0+. It has `camera: RealityViewCamera`, `cameraTarget`, `environment` and `renderingEffects`. | D | IP-03 |
| 2.5 | `RealityViewCamera.virtual` ("displays virtual RealityKit content") is **available on iOS 18.0**. `.spatialTracking` ("virtual content and camera passthrough, with tracking") is also iOS 18.0. The Apple pages fetched do not list a `.worldTracking` member, although third-party posts mention one. | D | IP-04 |
| 2.6 | `MeshResource.generateSphere(radius:)` is iOS 13+. `PhysicallyBasedMaterial.faceCulling` is iOS 15+ and "defaults to `back`". You can cull front faces or none (turning culling off may cost frame rate). This is what lets us render the inside of a sphere. Whether `UnlitMaterial` exposes the same property is **unverified** (its doc page returned 404); the fallback is a negative-scale sphere, which is our assumption and untested. | D / Unverified | IP-05, IP-06 |
| 2.7 | Metal Feature Set Tables (dated 23 Oct 2026): **A15 Bionic = Apple8**. Maximum 2D texture width and height for Apple3 through Apple9 (including Apple8) is **16,384 px**. Apple10 and Apple11 allow 32,768 px. The maximum cube-map face is also 16,384 px for Apple8. | D | IP-07 |
| 2.8 | Memory for uncompressed RGBA8: 8192×4096 = **128 MiB** (about 171 MiB with a full mip chain); 11904×5952 (Insta360 X4 72 MP, see 3.6) = **270 MiB**; 4096×2048 = **32 MiB**. These sizes fit the texture limit but are heavy for a 4 GB-class phone. Apple does not publish iPhone RAM, so the 4 GB figure is **unverified**. | Calc | IP-07, IP-29 |
| 2.9 | `CMMotionManager` provides device-motion data (attitude, rotation rate, gravity) from sensor fusion, at an interval set by `deviceMotionUpdateInterval` (seconds), with a selectable `CMAttitudeReferenceFrame`. "Create only one `CMMotionManager` object for your app." | D | IP-08 |

### Decision for AccessLens

- **Viewer: RealityKit `RealityView` with `content.camera = .virtual`** (iOS 18), an inward-facing textured sphere and a camera entity rotated by drag and/or CoreMotion attitude. This **contradicts the plan's "RealityKit *or* SceneKit"**: SceneKit is deprecated for new apps as of iOS 26 (IP-01, IP-02), so drop it. A small custom Metal renderer is the fallback if RealityKit sphere rendering misbehaves.
- Cap imported textures at **8192×4096** (and offer 4096×2048 as a low-memory tier). Downsample 72 MP camera exports on import or on the backend. Never upload a 270 MiB texture on an iPhone 13. Tiling is only needed above 16K, which we will not hit.
- Gyro look-around: one shared `CMMotionManager`, `.xArbitraryZVertical` frame (no compass dependency), with drag as the primary input and gyro as an opt-in. That is a choice for users with limited hand or arm movement, not a documented requirement.
- Device test needed (not done): frame rate and memory of an 8K sphere on iPhone 13, and the face-culling approach.

---

## 3. Panorama capture, stitching and import

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 3.1 | Apple Camera Pano: "Pan slowly in the direction of the arrow, keeping it on the center line." Vertical pans need landscape orientation. The guide never mentions 360° or spherical capture. A one-axis sweep cannot produce a full sphere (no zenith or nadir), so it is **not** a genuine equirectangular capture. | D + reasoning | IP-24 |
| 3.2 | OpenCV 4.x is licensed Apache 2.0 (from the repo LICENSE). Releases from 4.5.0 onward are Apache 2; 4.4.0 and earlier (and 3.x) are 3-clause BSD. | D (LICENSE) / D-snippet (4.5.0 note; opencv.org returned 403) | IP-25, IP-26 |
| 3.3 | The OpenCV `Stitcher::PANORAMA` mode "Expects images under perspective transformation and projects resulting pano to sphere" (`@sa SphericalWarper`). `SCANS` mode is affine. There is no documented guarantee of full-sphere output from handheld frames. | D | IP-27 |
| 3.4 | Google Photo Sphere XMP: namespace `http://ns.google.com/photos/1.0/panorama/`. Required fields are `ProjectionType`, `CroppedAreaImageWidth/HeightPixels`, `FullPanoWidth/HeightPixels` and `CroppedAreaLeft/TopPixels`. Optional fields include `PoseHeadingDegrees` (needed for Google Maps), `PosePitch/RollDegrees` and the `InitialView*` fields. "Google products currently support the value equirectangular only." | D | IP-28 |
| 3.5 | GPano allows **partial** panoramas: the cropped area can be smaller than the full sphere. A 2:1 aspect ratio alone does not prove a full sphere, and lacking 2:1 does not rule out a valid partial pano. | D | IP-28 |
| 3.6 | Insta360 X4 official specs: photo about 72 MP (11904×5952) or about 18 MP (5888×2944). Native files are INSP or DNG and must be exported (Studio or the app) to equirectangular JPEG. Third-party notes say editing can strip the 360 XMP. | D-snippet (vendor spec page via search) | IP-29 |
| 3.7 | RICOH THETA files carry GPano XMP with `ProjectionType: equirectangular`; one example is 5376×2688. Pose tags exist but are not honoured by every app. The vendor page api.ricoh could not be fetched (DNS failure). | D-snippet / Unverified | IP-30 |

### Decision for AccessLens

- **P0 = import genuine equirectangular images from 360 cameras.** This matches the plan. Validate in order: GPano `ProjectionType == equirectangular`, then the full-sphere check (`CroppedArea* == FullPano*`), then 2:1 dimensions as the fallback when XMP is missing. Store the result as `isFullSphere`, plus an initial heading from `PoseHeadingDegrees` when present.
- The **directional-photo fallback** must be labelled as such. Never present an iPhone Pano strip or a single photo as a 360° view, and do not map a non-spherical image onto a sphere as though it were one.
- On-device OpenCV stitching is P2 or out of scope: an extra dependency (Apache 2.0, attribution required), no sphere guarantee, and untested on A15. If stitching is ever needed, do it on the backend from a guided multi-shot capture, and flag the output "stitched (unverified seams)".
- Our import and redaction pipeline must **preserve the GPano XMP while stripping GPS** (see 7.4).

---

## 4. ARKit: tracking, relocalization, markers, QR, geotracking

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 4.1 | ARKit "requires … an iOS device with an A9 or later processor. Some ARKit features require later iOS versions or specific devices." Check `isSupported` per configuration. | D | IP-43 |
| 4.2 | `ARWorldTrackingConfiguration` gives 6DOF tracking with `detectionImages`, `maximumNumberOfTrackedImages`, `initialWorldMap` and `sceneReconstruction`. "Tracking can no longer be resumed once you pause the session." `sceneReconstruction` (mesh) needs LiDAR elsewhere in Apple's docs, which we did not verify here. | D | IP-42 |
| 4.3 | Tracking quality "is reduced when the camera can't see details, such as … a blank wall or the scene is too dark". Excessive motion degrades it. Tracking "relies on details … that … can be difficult to measure in real time without a degree of error." The fetched page does not quantify drift. | D | IP-36 |
| 4.4 | Tracking-limited reasons: `excessiveMotion`, `insufficientFeatures`, `initializing`, and `relocalizing` ("attempting to resume after an interruption"). | D | IP-35 |
| 4.5 | `ARWorldMap` holds the space-mapping state plus anchors and archives with `NSKeyedArchiver`, "across devices and versions". Anchors restore at the same positions "if the app launches in the same physical environment." | D | IP-31 |
| 4.6 | A session run with `initialWorldMap` starts in `limited(.relocalizing)`. If the map is reconciled, tracking becomes `normal` and "the current world coordinate system and anchors match". Otherwise, for example "if the device is in an entirely different place", "the session remains in the `relocalizing` state indefinitely." | D | IP-32 |
| 4.7 | Before saving, check `worldMappingStatus` (`notAvailable`, `limited`, `extending`, `mapped`); Apple's sample allows saving only when it is `extending` or `mapped`. Relocalization "is more likely to succeed if the user moves to areas … visited during the previous session". The sample shows a snapshot from save time to guide the user. Map capture requires a world-tracking session. | D | IP-33, IP-34, IP-37 |
| 4.8 | `ARReferenceImage`: "ARKit requires preprocessed image data and knowledge of the image's real-world dimensions." `physicalSize` is in metres. `validate(completionHandler:)` exists. | D | IP-38 |
| 4.9 | `ARImageAnchor`: use `transform` together with `referenceImage.physicalSize` for the image's extent. `automaticImageScaleEstimationEnabled` (default NO): "ARKit must know the physical size of an image in the real world to accurately estimate its real-world position." With it enabled, `estimatedScaleFactor` corrects the translation. | D | IP-39, IP-40 |
| 4.10 | `ARImageTrackingConfiguration` does no world tracking. It tracks known images in 6DOF only while they are in view. World tracking plus `detectionImages` keeps content placed "even after the image is no longer in view." | D | IP-41 |
| 4.11 | ARKit pages document no QR decoding. Vision `VNDetectBarcodesRequest` (iOS 11+) returns `VNBarcodeObservation`, and `VNBarcodeSymbology` includes `qr` and `microQR`. The Swift `DetectBarcodesRequest` is iOS 18+. | D | IP-46, IP-47, IP-48 |
| 4.12 | `DataScannerViewController.isSupported` "must have the A12 Bionic chip or later". iPhone 13 (A15) meets this. Also check `isAvailable` (permission). | D | IP-49 |
| 4.13 | `ARGeoTrackingConfiguration` needs A12+ and cellular (GPS). "Geotracking occurs exclusively outdoors." Localization imagery covers "specific areas in over 20 countries" and "doesn't include images of gated or pedestrian-only areas." Internet is required, and `checkAvailability` is false when imagery or network is missing. Whether Türkiye is covered is **unverified**. | D | IP-44, IP-45 |

### Decision for AccessLens

- **Manual checkpoint start plus a QR code to pick the checkpoint** fits the documented APIs. Decode the QR with `DataScannerViewController` (A12+, so iPhone 13 qualifies) or Vision (`VNDetectBarcodesRequest` on iOS 18; `DetectBarcodesRequest` also available). QR only identifies the checkpoint. It gives **no pose**.
- For an AR pose, a printed marker with a **measured physical size** (`ARReferenceImage` under world tracking) is the documented way to derive a venue transform. Store the marker's printed width, reject the anchor if `estimatedScaleFactor` deviates (threshold to be set by device test), and treat relocalization from `ARWorldMap` as best-effort. It can stay in `relocalizing` indefinitely (IP-32).
- **No AR route ribbon without a valid venue transform** is consistent with the docs. Show the ribbon only when tracking is `normal` and a marker or world-map alignment has succeeded. On `limited(...)`, hide the ribbon and fall back to the panorama plus text directions.
- Do not use ARGeoTracking: it is outdoor-only, excludes pedestrian-only areas, and coverage in Türkiye is unknown.
- Drift is not quantified by Apple. Re-anchor at every checkpoint, and measure drift per metre ourselves on device (not done).

---

## 5. RoomPlan, Object Capture, Gaussian splatting

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 5.1 | `RoomCaptureSession.isSupported` is "`true` if the device contains a LiDAR Scanner; otherwise, `false`." RoomPlan scanning "relies on a camera, LiDAR, and other sensors". **iPhone 13 (non-Pro, no LiDAR) cannot run RoomPlan.** | D | IP-50, IP-51 |
| 5.2 | `PhotogrammetrySession` (reconstruction from images) is available on macOS 12+ and iOS/iPadOS 17+. `isSupported` "Returns `true` if the current hardware supports Object Capture." Limits are device-specific. | D | IP-52 |
| 5.3 | WWDC23: "Object Capture is available on iPhone 12 Pro, iPad Pro 2021, and the later models." LiDAR is used for low-texture objects. Whether iPhone 13 (non-Pro) counts among the "later models" is **unclear**: the list names only Pro devices, so we assume it does not, and `ObjectCaptureSession.isSupported` would settle it at runtime. | D / Unverified | IP-53, IP-54 |
| 5.4 | The original INRIA 3D Gaussian Splatting code: "THE USER CANNOT USE, EXPLOIT OR DISTRIBUTE THE SOFTWARE FOR COMMERCIAL PURPOSES" without permission; rights are granted "for research purposes." | D (licence) | IP-55 |
| 5.5 | `gsplat` (nerfstudio) is "CUDA accelerated rasterization of gaussians" under **Apache-2.0**, so it is a backend (NVIDIA GPU) training and rendering option. | D (licence) | IP-56 |
| 5.6 | MetalSplatter renders 3D Gaussian splats with Metal on iOS, macOS and visionOS, under the **MIT** licence. Whether it performs well on A15 is untested. | D (licence) | IP-57 |

### Decision for AccessLens

- RoomPlan is out of scope for the iPhone 13 target. If added later, gate it behind `RoomCaptureSession.isSupported` as a LiDAR-only, staff-device extra.
- Object Capture is out of the P0 path. Mac-side `PhotogrammetrySession` is a possible tool for staff-made 3D assets, not for navigation.
- Gaussian splatting is **not P0/P1**. If explored, use gsplat (Apache-2.0) on the backend plus MetalSplatter (MIT) on the client, and **never the INRIA reference code**, which is non-commercial only. Check each dependency's licence again before adopting it.

---

## 6. Indoor routing and data standards

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 6.1 | Dijkstra (1959), "A note on two problems in connexion with graphs", *Numer. Math.* 1, 269–271, doi:10.1007/BF01386390. This is the standard reference for single-source shortest paths with non-negative edge weights. | D (bibliographic) | IP-58 |
| 6.2 | Hart, Nilsson and Raphael (1968), the A* paper, *IEEE Trans. SSC* 4(2):100–107, doi:10.1109/TSSC.1968.300136. With an admissible heuristic it finds a minimum-cost path while expanding fewer nodes. | D (bibliographic) | IP-59 |
| 6.3 | IMDF 1.0.0 is OGC Community Standard 20-094, "Copyright© 2021 Apple and Open Geospatial Consortium", royalty-free. It has 16 feature types (Venue, Building, Footprint, Level, Unit, Fixture, Section, Geofence, Kiosk, Detail, Opening, Amenity, Anchor, Occupant, Address, Relationship) and is GeoJSON-based. The fetched overview describes **no routing graph**. | D | IP-60 |
| 6.4 | IMDF Accessibility categories are `assisted.listening, braille, hearing, hearingloop, signlanginterpreter, tactilepaving, tdd, trs, volume, wheelchair`. Relationship categories include `traversal`, `traversal.path`, `elevator`, `ramp` and `stairs`. The Categories page lists **no width or slope attribute**. | D | IP-61 |
| 6.5 | IMDF glossary guidance (snippet only): a ramp or elevator mapped without `accessibility: ["wheelchair"]` only *implies* ADA compliance; setting it states compliance *explicitly*. | D-snippet | IP-62 |
| 6.6 | OGC IndoorGML "intentionally focuses on modelling indoor spaces for navigation purposes". Versions are 1.0 → 1.1 (19-011r4) → 2.0 Part 1 Conceptual Model (22-045r5). The fetched page did not describe the node-edge or dual-graph model. | D | IP-63 |
| 6.7 | OSM Simple Indoor Tagging uses `indoor=room|area|corridor|wall|door|level`, `level=*` and `repeat_on`. It defines no formal routing graph; routing relies on shared door nodes. With POI-only levels, "routing would not be supported without additional indoor elements." The page does not state formal approval. | D | IP-64 |
| 6.8 | OSM `wheelchair=yes|limited|no|designated`. `limited` is roughly a step of no more than 7 cm, `no` a step higher than 7 cm. There is "no default value", so a missing tag means **unknown**, not yes. `width` and `incline` are listed as relevant but not defined there. | D | IP-65 |
| 6.9 | The OpenSidewalks Schema is "explicitly a network schema" (nodes and edges) with `incline` (signed), `width` (m), `surface`, `foot`, and kerb nodes (`raised/rolled/lowered/flush`). It has a "generic curb" for undetermined types. DEM-derived incline is "more likely to be an underestimation." The schema licence is **CC BY-ND 4.0**. | D | IP-66, IP-67 |
| 6.10 | AccessMap "supports pedestrian route planning with customizable mobility preferences" (UW Taskar Center, TCAT). Its repo uses the Unweaver routing engine. The fetched pages show no repo licence. | D | IP-68, IP-69 |
| 6.11 | OpenTripPlanner models wheelchair uncertainty explicitly: `unknownCost` 600, `inaccessibleCost` 3600, and `onlyConsiderAccessible` (default **true**: "exclude unknown accessibility and inaccessible stops/trips/elevators"). It also has `maxSlope` (8.33%), `slopeExceededReluctance` and `stairsReluctance` 25. | D | IP-70 |

### Decision for AccessLens

- **Dijkstra over a checkpoint graph** is the right P0 (graphs of tens to hundreds of nodes). A* adds little at that size and needs a metric heuristic, which we lack before a venue transform exists. Keep edge costs non-negative, as Dijkstra requires (IP-58).
- Model accessibility as **three states: known-ok, known-blocked, unknown** (OSM has no default, IP-65; OTP has separate unknown and inaccessible costs, IP-70). Default the wheelchair profile to excluding blocked edges and either excluding unknown edges or costing them heavily, and **always tell the user when a route includes unknown edges**. Store width and incline as nullable measurements with a source and date. IMDF has no fields for them (IP-61).
- Keep our own graph schema internally and stay IMDF-compatible at the edges: map Venue, Level and Opening, and map `Relationship(traversal/elevator/ramp)` to graph edges. Plan IMDF export or import as P2. IndoorGML is a reference only.
- Do not copy OpenSidewalks schema text into our own schema. Its licence is CC BY-ND (no derivatives). Use the concepts and cite the source. Legal review is needed before any reuse of its text.

---

## 7. Privacy: redaction and metadata

### Findings

| # | Finding | Level | Source |
|---|---|---|---|
| 7.1 | `VNDetectFaceRectanglesRequest` (iOS 11+) and the Swift `DetectFaceRectanglesRequest` (iOS 18+) "find faces within an image" and return bounding boxes. | D | IP-71, IP-72 |
| 7.2 | Vision has no dedicated licence-plate or screen detector in the pages we reviewed. Third-party projects combine rectangle detection or a custom Core ML model with `VNRecognizeTextRequest` OCR. | D-snippet (third-party) / not found in Apple docs | IP-76 |
| 7.3 | Face rectangles detected on an equirectangular image are affected by projection distortion near the poles. Detecting on reprojected perspective tiles is our assumption; it is **untested** and Apple does not document it. | Unverified | — |
| 7.4 | `kCGImageMetadataShouldExcludeGPS` excludes GPS from EXIF and XMP on write. However, it "doesn't filter any proprietary location data in the manufacturer's EXIF MakerNote or in custom XMP properties." | D | IP-73 |
| 7.5 | GDPR is Regulation (EU) 2016/679, confirmed on EUR-Lex. The Article 4(1) and Article 25 text was beyond the fetched portion, so it was not read. | D (identity only) | IP-74 |
| 7.6 | KVKK is Law No. 6698 (ratified 24/3/2016, Official Gazette 7/4/2016 No. 29677). The English page notes the Turkish text prevails. A 2024 amendment touches Articles 6 and 9. The kvkk.gov.tr fetch failed (certificate error). | D-snippet / Unverified | IP-75 |

### Decision for AccessLens

- Redact before upload, on device: Vision face detection on perspective reprojections of the panorama (device test needed), then a **mandatory human review** step for faces, plates and screens. Do not claim automatic plate or screen redaction in P0.
- Metadata: re-encode with an **allow-list** (keep orientation, dimensions and GPano XMP; drop GPS, MakerNote, serial numbers and unknown XMP). Do not rely on `kCGImageMetadataShouldExcludeGPS` alone (IP-73). Re-strip on the backend as a second gate.
- KVKK and GDPR: treat venue imagery that contains people as personal data in design (consent, minimisation, a removal path). **No legal conclusions here**; get legal review before collecting public venue imagery.

---

## Plan check (how the plan holds against the documented evidence)

| Plan item | Verdict |
|---|---|
| P0 imported genuine equirect + directional photo fallback | Supported. Validate GPano and full-sphere status; cap the texture at 8K. |
| RealityKit **or** SceneKit sphere viewer | **Change:** RealityKit (`.virtual`, iOS 18) only. SceneKit is deprecated for new apps as of iOS 26. |
| Manual checkpoint start + QR to pick checkpoint | Supported (DataScanner A12+ / Vision). QR gives identity, not pose. |
| No AR route ribbon without valid venue transform | Supported. Relocalization can hang indefinitely, and image markers need a true physical size. |
| Dijkstra over checkpoint graph | Supported. Add a three-state accessibility model with unknown ≠ ok. |

## Limitations of this research

- Nothing was tested on a device or in a build. Every performance claim (8K sphere frame rate and memory, face detection on panoramas, marker accuracy, drift) is open and needs an iPhone 13 run.
- Apple documentation was read through the developer-site JSON endpoints, which reflect the **current** (iOS 26.x) documentation. Per-member availability was checked only where noted.
- Not fetched or failed: opencv.org (403), the OpenCV Stitcher HTML docs (403), api.ricoh (DNS), kvkk.gov.tr (certificate), the `UnlitMaterial.faceCulling` page (404) and `RealityViewCamera.worldTracking` (404). Claims that depend on these are marked D-snippet or Unverified.
- Vendor camera specs (Insta360) and press reports (Street View app shutdown) come from search summaries, not first-hand reads.
- iPhone 13 RAM, ARGeoTracking coverage in Türkiye, and Object Capture on iPhone 13 (non-Pro) were not confirmed.
- Licence notes are factual pointers only, not legal advice. The GDPR and KVKK content was not analysed.
- "Not found on the fetched page" does not mean a feature is absent, for example IMDF width/slope or Look Around custom imagery. For Look Around, the conclusion rests on the API surface, not an explicit Apple statement.

## Source register

All sources accessed 2026-11-28. Licence is listed only where it matters for reuse.

| ID | Title | URL | Used for | Licence |
|---|---|---|---|---|
| IP-01 | WWDC25 288 "Bring your SceneKit project to RealityKit" | https://developer.apple.com/videos/play/wwdc2025/288/ | 2.1 | — |
| IP-02 | SceneKit framework docs; `SCNScene.background` | https://developer.apple.com/documentation/scenekit ; https://developer.apple.com/documentation/scenekit/scnscene/background | 2.2, 2.3 | — |
| IP-03 | `RealityViewCameraContent` | https://developer.apple.com/documentation/realitykit/realityviewcameracontent | 2.4 | — |
| IP-04 | `RealityViewCamera` (`.virtual`, `.spatialTracking`) | https://developer.apple.com/documentation/realitykit/realityviewcamera | 2.5 | — |
| IP-05 | `MeshResource.generateSphere(radius:)` | https://developer.apple.com/documentation/realitykit/meshresource/generatesphere(radius:) | 2.6 | — |
| IP-06 | `PhysicallyBasedMaterial.faceCulling` | https://developer.apple.com/documentation/realitykit/physicallybasedmaterial/faceculling-swift.property | 2.6 | — |
| IP-07 | Metal Feature Set Tables (PDF, 23 Oct 2026) | https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf | 2.7, 2.8 | — |
| IP-08 | `CMMotionManager` | https://developer.apple.com/documentation/coremotion/cmmotionmanager | 2.9 | — |
| IP-09 | `MKLocalSearch` | https://developer.apple.com/documentation/mapkit/mklocalsearch | 1.1, 1.3 | — |
| IP-10 | `MKLocalSearch.Request` | https://developer.apple.com/documentation/mapkit/mklocalsearch/request | 1.2 | — |
| IP-11 | `MKError.Code.loadingThrottled` | https://developer.apple.com/documentation/mapkit/mkerror/code/loadingthrottled | 1.3 | — |
| IP-12 | `MKMapItem.identifier` | https://developer.apple.com/documentation/mapkit/mkmapitem/identifier-swift.property | 1.4 | — |
| IP-13 | `MKLookAroundScene` | https://developer.apple.com/documentation/mapkit/mklookaroundscene | 1.5, 1.7 | — |
| IP-14 | `MKLookAroundSceneRequest` | https://developer.apple.com/documentation/mapkit/mklookaroundscenerequest | 1.5, 1.7 | — |
| IP-15 | `LookAroundPreview` | https://developer.apple.com/documentation/mapkit/lookaroundpreview | 1.6 | — |
| IP-16 | Street View Publish API overview | https://developers.google.com/streetview/publish | 1.8 | — |
| IP-17 | Street View Publish API usage limits | https://developers.google.com/streetview/publish/limits | 1.10 | — |
| IP-18 | Street View Publish API terms | https://developers.google.com/streetview/publish/terms | 1.11 | Google APIs ToS |
| IP-19 | Street View Publish API RPC reference | https://developers.google.com/streetview/publish/reference/rpc/google.streetview.publish.v1 | 1.8, 1.9 | — |
| IP-20 | 9to5Google: Street View app shutting down (secondary) | https://9to5google.com/2022/11/01/google-street-view-app-shutting-down/ | 1.13 | — |
| IP-21 | Maps JavaScript API: Street View (custom panoramas) | https://developers.google.com/maps/documentation/javascript/streetview | 1.14 | — |
| IP-22 | Maps SDK for iOS: Street View | https://developers.google.com/maps/documentation/ios-sdk/streetview | 1.15 | — |
| IP-23 | Google Maps user-contributed content policy | https://support.google.com/contributionpolicy/answer/7400114 | 1.12 | — |
| IP-24 | Apple iPhone User Guide: Take panoramic photos | https://support.apple.com/guide/iphone/take-panoramic-photos-iph7e06402b4/ios | 3.1 | — |
| IP-25 | OpenCV LICENSE (4.x branch) | https://github.com/opencv/opencv/blob/4.x/LICENSE | 3.2 | Apache-2.0 |
| IP-26 | OpenCV 4.5.0 release notes / licence page (403; search snippet) | https://opencv.org/opencv-4-5-0/ ; https://opencv.org/license/ | 3.2 | Apache-2.0 from 4.5.0 |
| IP-27 | OpenCV `stitching.hpp` (4.x) | https://raw.githubusercontent.com/opencv/opencv/4.x/modules/stitching/include/opencv2/stitching.hpp | 3.3 | Apache-2.0 |
| IP-28 | Google Photo Sphere XMP metadata | https://developers.google.com/streetview/spherical-metadata | 3.4, 3.5 | — |
| IP-29 | Insta360 X4 specs (via search) | https://www.insta360.com/specs/x4 | 3.6, 2.8 | — |
| IP-30 | RICOH THETA metadata (api.ricoh unreachable; community thread via search) | https://api.ricoh/docs/theta-web-api-v2.1/commands/camera._get_metadata/ ; https://community.theta360.guide/t/how-to-adjust-ricoh-theta-image-orientation-with-xmp-data/1279 | 3.7 | — |
| IP-31 | `ARWorldMap` | https://developer.apple.com/documentation/arkit/arworldmap | 4.5 | — |
| IP-32 | `ARWorldTrackingConfiguration.initialWorldMap` | https://developer.apple.com/documentation/arkit/arworldtrackingconfiguration/initialworldmap | 4.6 | — |
| IP-33 | `ARSession.getCurrentWorldMap(completionHandler:)` | https://developer.apple.com/documentation/arkit/arsession/getcurrentworldmap(completionhandler:) | 4.7 | — |
| IP-34 | `ARFrame.WorldMappingStatus` | https://developer.apple.com/documentation/arkit/arframe/worldmappingstatus-swift.enum | 4.7 | — |
| IP-35 | `ARCamera.TrackingState.Reason` | https://developer.apple.com/documentation/arkit/arcamera/trackingstate-swift.enum/reason | 4.4 | — |
| IP-36 | Understanding world tracking | https://developer.apple.com/documentation/arkit/understanding-world-tracking | 4.3 | — |
| IP-37 | Saving and loading world data (sample) | https://developer.apple.com/documentation/arkit/saving-and-loading-world-data | 4.7 | — |
| IP-38 | `ARReferenceImage` | https://developer.apple.com/documentation/arkit/arreferenceimage | 4.8 | — |
| IP-39 | `ARImageAnchor` | https://developer.apple.com/documentation/arkit/arimageanchor | 4.9 | — |
| IP-40 | `automaticImageScaleEstimationEnabled` | https://developer.apple.com/documentation/arkit/arworldtrackingconfiguration/automaticimagescaleestimationenabled | 4.9 | — |
| IP-41 | `ARImageTrackingConfiguration` | https://developer.apple.com/documentation/arkit/arimagetrackingconfiguration | 4.10 | — |
| IP-42 | `ARWorldTrackingConfiguration` | https://developer.apple.com/documentation/arkit/arworldtrackingconfiguration | 4.2 | — |
| IP-43 | Verifying device support and user permission | https://developer.apple.com/documentation/arkit/verifying-device-support-and-user-permission | 4.1 | — |
| IP-44 | `ARGeoTrackingConfiguration` | https://developer.apple.com/documentation/arkit/argeotrackingconfiguration | 4.13 | — |
| IP-45 | `ARGeoTrackingConfiguration.checkAvailability` | https://developer.apple.com/documentation/arkit/argeotrackingconfiguration/checkavailability(completionhandler:) | 4.13 | — |
| IP-46 | `VNDetectBarcodesRequest` | https://developer.apple.com/documentation/vision/vndetectbarcodesrequest | 4.11 | — |
| IP-47 | `VNBarcodeSymbology` | https://developer.apple.com/documentation/vision/vnbarcodesymbology | 4.11 | — |
| IP-48 | `DetectBarcodesRequest` | https://developer.apple.com/documentation/vision/detectbarcodesrequest | 4.11 | — |
| IP-49 | `DataScannerViewController.isSupported` | https://developer.apple.com/documentation/visionkit/datascannerviewcontroller/issupported | 4.12 | — |
| IP-50 | RoomPlan | https://developer.apple.com/documentation/roomplan | 5.1 | — |
| IP-51 | `RoomCaptureSession.isSupported` | https://developer.apple.com/documentation/roomplan/roomcapturesession/issupported | 5.1 | — |
| IP-52 | `PhotogrammetrySession` | https://developer.apple.com/documentation/realitykit/photogrammetrysession | 5.2 | — |
| IP-53 | `ObjectCaptureSession.isSupported` | https://developer.apple.com/documentation/realitykit/objectcapturesession/issupported | 5.3 | — |
| IP-54 | WWDC23 10191 "Meet Object Capture for iOS" | https://developer.apple.com/videos/play/wwdc2023/10191/ | 5.3 | — |
| IP-55 | INRIA gaussian-splatting LICENSE | https://github.com/graphdeco-inria/gaussian-splatting/blob/main/LICENSE.md | 5.4 | Non-commercial research |
| IP-56 | gsplat (nerfstudio) | https://github.com/nerfstudio-project/gsplat | 5.5 | Apache-2.0 |
| IP-57 | MetalSplatter | https://github.com/scier/MetalSplatter | 5.6 | MIT |
| IP-58 | Dijkstra 1959, Numer. Math. 1 | https://doi.org/10.1007/BF01386390 | 6.1 | — |
| IP-59 | Hart, Nilsson, Raphael 1968, IEEE TSSC 4(2) | https://doi.org/10.1109/TSSC.1968.300136 | 6.2 | — |
| IP-60 | IMDF 1.0.0 OGC Community Standard 20-094 | https://docs.ogc.org/cs/20-094/index.html | 6.3 | Royalty-free (© Apple & OGC) |
| IP-61 | IMDF Categories | https://docs.ogc.org/cs/20-094/Categories/index.html | 6.4 | as IP-60 |
| IP-62 | IMDF Glossary (search snippet) | https://docs.ogc.org/cs/20-094/Glossary/index.html | 6.5 | as IP-60 |
| IP-63 | OGC IndoorGML | https://www.ogc.org/standards/indoorgml/ | 6.6 | OGC |
| IP-64 | OSM Simple Indoor Tagging | https://wiki.openstreetmap.org/wiki/Simple_Indoor_Tagging | 6.7 | Wiki CC BY-SA |
| IP-65 | OSM Key:wheelchair | https://wiki.openstreetmap.org/wiki/Key:wheelchair | 6.8 | Wiki CC BY-SA |
| IP-66 | OpenSidewalks Schema | https://github.com/OpenSidewalks/OpenSidewalks-Schema | 6.9 | see IP-67 |
| IP-67 | OpenSidewalks Schema LICENSE | https://raw.githubusercontent.com/OpenSidewalks/OpenSidewalks-Schema/main/LICENSE | 6.9 | CC BY-ND 4.0 |
| IP-68 | AccessMap repo | https://github.com/AccessMap/accessmap | 6.10 | not stated on page |
| IP-69 | Taskar Center for Accessible Technology (UW) | https://tcat.cs.washington.edu/ | 6.10 | — |
| IP-70 | OpenTripPlanner: Accessibility | https://docs.opentripplanner.org/en/latest/Accessibility/ | 6.11 | — |
| IP-71 | `VNDetectFaceRectanglesRequest` | https://developer.apple.com/documentation/vision/vndetectfacerectanglesrequest | 7.1 | — |
| IP-72 | `DetectFaceRectanglesRequest` | https://developer.apple.com/documentation/vision/detectfacerectanglesrequest | 7.1 | — |
| IP-73 | `kCGImageMetadataShouldExcludeGPS` | https://developer.apple.com/documentation/imageio/kcgimagemetadatashouldexcludegps | 7.4 | — |
| IP-74 | Regulation (EU) 2016/679 (GDPR), EUR-Lex | https://eur-lex.europa.eu/eli/reg/2016/679/oj | 7.5 | — |
| IP-75 | KVKK Law No. 6698 (English; fetch failed) | https://www.kvkk.gov.tr/Icerik/6649/Personal-Data-Protection-Law | 7.6 | — |
| IP-76 | Third-party plate/PII redaction examples (search only) | https://github.com/emlavankhoahienma-hue/SafeRedact ; https://nikoskatsikanis.com/blog/ios-plate-ocr/ | 7.2 | SafeRedact: MIT (per search) |
