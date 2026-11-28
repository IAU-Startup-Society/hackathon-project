# 05 — AccessCapture and AccessView

## 1. AccessCapture (what a contributor does)

| Step | Implementation | State |
|---|---|---|
| Pick/create the place, floor and checkpoint | Existing Capture flow (`POST /v1/places`, `POST /v1/places/{id}/checkpoints` with `floorLevelIndex`) | Existing |
| Capture photos at checkpoints; AI proposes features (positive and barriers) | Existing Lens/Capture with Gemini suggestions; human review before publish | Existing |
| Connect checkpoints ("From here you can reach…" with mode) | Existing `ConnectStep` → `POST …/connections`; now optionally with a length + method | Existing + 0008 |
| Record evidence on a connection (width, slope, steps, door type, surface, threshold, elevator) | `POST …/connections/{id}/evidence` — manual, contributor-confirmed, **private draft** | **New (API only; no in-app form yet)** |
| Review + publish | Observations: existing scan publish. Graph: `POST …/graph/publish` snapshots the graph and publishes pending connection evidence in one transaction | **New** |
| Tour authoring (photos, links, hotspots) | Existing manifest loader `pnpm tour:load` + tour API | Existing |

A camera path is never a connection; a tour link is never a connection. Measurements are typed by quantity, unit, method, uncertainty and date; visual and AR estimates are stored but never used for routes or results. Dimensions are never inferred from uncalibrated images.

Not built (honest fallbacks): guided multi-image panorama capture and stitching (P1; research 02 §3 — iPhone Pano is not spherical, OpenCV stitching is a backend option); capture-quality feedback for 360° sets; seated-height capture metadata. The P0 fallback is **directional photos labelled as photos** (the existing walkthrough) plus **import of genuine 2:1 equirectangular images** (upload kind `panorama_equirect`, 2:1 check already enforced server-side).

## 2. AccessView viewer modes

| Mode | When | Behaviour |
|---|---|---|
| Directional photo (`flat`) | Every real T Blok stop today | Aspect-fitted photo, hotspots and link markers at normalised image coordinates; never panned as if it were 360° |
| 360° still (`equirectangular`) | Only genuine equirectangular images (none captured yet) | **New native viewer** (below) |
| Partial (`cylindrical_partial`) | — | Text fallback: covered angle is not recorded, so the viewer will not pretend to know it |
| Text tour | Always available | Accessible list of stops, links and hotspots |

## 3. Native 360° viewer (TourFeature, commit `6ca188b`)

- **Renderer:** RealityKit `RealityView` with a virtual camera (iOS 18+ APIs checked in the 26.4 SDK interfaces). SceneKit was not used: soft-deprecated at WWDC25 (02, IP-01). The sphere is built with `MeshDescriptor` (128 × 64) so that each vertex's texture coordinate is the same yaw/pitch used by the hotspot projection — no mirroring, no seam (the ±180° column is duplicated).
- **Orientation:** yaw 0 = image centre, positive to the right; pitch positive up, clamped ±85°; field of view 40°–100° on the shorter side.
- **Controls:** drag, pinch, double-tap recenter; visible ≥ 44 pt buttons Look left/right/up/down/Recenter; VoiceOver adjustable value ("Facing 30° right of the start view, 15° up") with named actions incl. "Open point: …" for every hotspot; device-motion look-around off by default and disabled under Reduce Motion.
- **Hotspots vs links:** reuse the existing distinct `HotspotMarker` / `LinkMarker`, projected from spherical anchors, hidden behind the camera.
- **Transitions:** if both stops have a north offset, the compass heading is preserved (direction of the link, else current view); otherwise the target opens at its initial yaw. Reduce Motion → no animation.
- **Memory:** textures capped at **4096 px** wide, downsampled while decoding (8192 × 4096 RGBA ≈ 128 MiB, ~171 MiB with mipmaps — 02 §2). Raise `PanoramaGeometry.maxTextureWidth` only after measuring on the iPhone 13.
- **Honesty labels:** "360° tour", "360° still image · capture date unknown/captured <date>", "Demo fixture", "Test pattern". Captured imagery is historical; report times are shown separately in RouteFeature.
- **Journey preview:** `TourViewerView(tourID:initialNodeID:)`; RouteFeature's "View photo" opens the tour at the stop taken at that checkpoint (`RouteCheckpointRef.tourStop`).

**Fixture:** a separate labelled FX-01 "360° viewer test pattern" tour (two drawn TEST PATTERN stops, north offsets 0° and 90°) used by unit/UI tests via `-ALOpenFixturePanorama YES`. It is not listed for any place, so no venue appears to have a 360° tour it never had.

**Not verified:** iPhone 13 frame rate and memory, device-motion on hardware, a real 360° photo end to end (none exists).
