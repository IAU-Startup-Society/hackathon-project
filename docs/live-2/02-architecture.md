# 02 — Architecture (as implemented)

## 1. Pipeline

```text
ARSession (one camera session; ARSessionController) ──every frame──► LiveVisionPipeline.handle(ARFrame)   [main]
   │  copies: camera transform, displayTransform, tracking; never retains ARFrame
   │  scheduler: latest frame wins, ≤1 inference in flight, ≥1/12 s apart (0.5 s when thermal = serious, stop at critical)
   ▼ deep copy of capturedImage (PixelBufferCopy)
SegmentationEngine (own serial DispatchQueue) → SegmentationModelAdapter (CoreMLSemanticSegmenter: DETR via Vision)
   → SegmentationMap (448×448 class ids, upright, scale-fill) → InstanceExtractor (per-label connected components,
     floor contact, footprint)                                                                        [background]
   ▼ back on main, dropped if AR session / epoch changed or Lens paused/stopped
ObjectTracker (stable ids, rotation-predicted association, confirm after 2 hits, expiry: 3 misses / 0.9 s / left view)
   ▼
Floor raycasts of each visible track's footprint (existing plane → else estimated plane; must be ≥0.5 m below camera)
   → GroundRelation (forward / lateral metres in the camera-heading frame)
   ▼
TraversabilityEngine(needs: MobilityNeeds from AccessDNA) → Assessment {state, reasons, geometry quality}
   ▼
LiveRenderFrame every AR frame → LiveOverlayUIView (CALayer mask texture + CAShapeLayer outlines + labels)
SwiftUI HUD (status, profile, pause, summary) observes pipeline.items at inference rate

LiveLensController (cloud, ≤1 request in flight, every ≥3 s when the scene changed, refresh ≤9 s, backoff, Retry-After)
   → pipeline.cloudCandidate(): upright JPEG ≤768 px of the last analysed frame + local detections at that frame
   → LensService.analyzeLive → POST /v1/live/frames (stateless) → Gemini live-2026.11-1
   → CloudFusion.associate(trackRef, then IoU vs the track's box *at that frame*; drop if > 6 s old or session changed)
   → SemanticHint on live tracks; unmatched → "cloud only" list (+ dashed "approximate" box only while the camera turned < 5°)
```

## 2. Coordinate spaces (explicit types)

| Space | Type | Convention |
|---|---|---|
| Upright-normalised image | `UprightPoint`, `UprightRect` | 0…1, origin top-left, y down; = the uploaded upright photo; region hints, masks, cloud boxes |
| Map pixels | `SegmentationMap`, `InstanceMask` | integer cells covering the upright image, no letterbox |
| Sensor pixels | `ImageTransform`, `CameraIntrinsics` | `capturedImage` (landscape) |
| View | `CGPoint` | ARView coordinates (aspect-fill via `displayTransform`) |
| World / heading frame | `SIMD3<Float>`, `HeadingFrame`, `GroundRelation` | ARKit metres, y up; heading = camera −z projected on the floor |

`OverlayProjection` = `V · D · P⁻¹ · H · P · A` (upright → sensor-normalised → sensor px → rotation homography `K·F·R_nowᵀ·R_then·F·K⁻¹` → normalised → `displayTransform` → view). Exact for camera rotation; translation parallax is not compensated (the next inference replaces the mask, ~83 ms target). Converted to a `CATransform3D` for the mask layer; outlines are re-projected point by point every frame.

## 3. Components and files

| Component | File | Notes |
|---|---|---|
| Frame context, label roles | `SpatialKit/Live/LiveTypes.swift` | `LiveFrameContext` (id, session, timestamp, orientation, sizes, intrinsics, pose, tracking, depth flag) |
| Model seam + DETR adapter + engine | `SpatialKit/Live/SegmentationEngine.swift` | `SegmentationModelAdapter`, `CoreMLSemanticSegmenter`, `SegmentationEngine` |
| Instances, contours | `SpatialKit/Live/InstanceExtraction.swift` | pixel-boundary loops keep holes (leg gaps) |
| Tracking | `SpatialKit/Live/ObjectTracker.swift` | `LiveTrack`, `ObjectTracker` |
| Traversability | `SpatialKit/Live/Traversability.swift` | `MobilityNeeds`, `GroundRelation`, `TraversabilityEngine` |
| Projection | `SpatialKit/Live/OverlayProjection.swift` | homography, CA transform |
| Cloud scheduling/fusion | `SpatialKit/Live/CloudFusion.swift` | `CloudScheduler`, `CloudFusion` |
| Pipeline | `SpatialKit/Live/LiveVisionPipeline.swift` | `@MainActor @Observable` |
| AR hook | `SpatialKit/Session/ARSessionController.swift` | `frameObserver` (one line in the delegate) |
| Lens controller | `LensFeature/LiveLensController.swift` | lifecycle, status, live-cloud consent, alerts |
| Renderer | `LensFeature/LiveOverlayView.swift` | Core Animation; no per-pixel views |
| HUD | `LensFeature/LiveHUD.swift`, `LiveText.swift` | EN/TR strings in `Resources/Localizable.xcstrings` |
| Photo mode masks | `LensFeature/PhotoSegmentationOverlay.swift` | same model on a still photo (Simulator, Tier C) |
| Screen hooks | `LensFeature/LensScreen.swift` | `syncLive()`, overlay in `ARStage`, HUD rows |
| Domain + client | `Domain/LiveSemantic.swift`, `APIClient/LiveLensService+Live.swift` | `LensService.analyzeLive` (default: unavailable) |
| Backend | `src/live/*`, `src/analysis/prompts/live-2026.11-1.ts`, `GeminiAnalysisProvider.generateStructured` | stateless route |
| Contract | `packages/contracts/src/live.ts` | `LiveFrameMeta`, `LiveObservation`, `LiveAnalysisResponse` |

## 4. Separation of concerns

- The UI never talks to a model; it reads `LiveRenderFrame` / `LiveTrack` / `Assessment`. Swapping DETR for another adapter touches only `SegmentationEngine.swift`.
- Final risk classification is deterministic Swift (`TraversabilityEngine`); the LLM only adds coded hints, and only refines the path relation when the phone has no metric geometry.
- The 2D camera-aligned overlay is not a 3D mesh. RealityKit world anchors remain only for the reviewed findings (existing `MarkerStore`), not for moving objects.
