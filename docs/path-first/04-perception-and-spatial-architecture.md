# 04 — Perception and spatial architecture (as implemented)

## 1. Pipeline

```text
ARSession (one camera; ARSessionController)  ──every AR frame──►  LiveVisionPipeline.handle  [main]
   │ copies pose, intrinsics, displayTransform, tracking; scheduler: latest frame wins, 1 in flight, adaptive pacing
   ▼
SegmentationEngine (own queue): DETR → SegmentationMap (448×448 class ids, upright, scale-fill) → instances
   ▼ main (dropped if session/epoch changed or paused)
ObjectTracker → floor raycasts per track (Live 2.0, unchanged)
   ▼
NEW updatePassage(result)                                                     docs/path-first/02 PF-03..05
   GroundClassGrid(map)            112 cols, 3×3 majority vote, bottom-connected floor flood fill
   ├─ ImagePassageAnalyzer         non-metric band of connected floor ahead (always computed)
   └─ if tracking normal AND FloorPlaneEstimator / estimated-plane raycasts give a floor:
        GroundProjector            connected-floor cells + floor-boundary contact points → floor plane (world x/z)
        GroundGrid.integrate       session-local 0.1 m grid, unknown/floor/occupied/levelChange/doorway, TTL → unknown
        PassagePlanner.plan        heading-frame raster 65×61, clearance, inflation, Dijkstra, LOS smoothing
      else  → .imageOnly(image band)
   ▼
reassess: TraversabilityInput.passageRelation = PassageRelevance(track ground points | footprint, passage)
          → inPassage / endsPassage → in path;  outside → quiet   (replaces the camera-heading band when a passage exists)
   ▼
LiveRenderFrame every AR frame: passage (world) + GroundOverlayProjection(current pose)  →  LiveOverlayUIView
   one dashed line + stop bar + ≤ 1 object footprint line + label;  developer view: masks/outlines/cloud boxes
SwiftUI: PathTopBar · PassageCard · PassageDetailsSheet  (observe pipeline.passage / items at inference rate)
```

## 2. Typed coordinate spaces

| Space | Types | Used for |
|---|---|---|
| Upright-normalised image (0…1, top-left, y down) | `UprightPoint`, `UprightRect`, `ImagePassage` | masks, boxes, image-only band |
| Class-grid cells | `GroundClassGrid` (cols × rows over the upright image) | ground classes, connected floor |
| Sensor pixels | `CameraIntrinsics`, `ImageTransform` | rays (portrait: image-down = camera +x — tested) |
| Session world (ARKit metres, y up) | `SIMD3<Float>`, `GroundGrid`, `CandidatePassage.points` | ground evidence, passage geometry; **never mixed across AR sessions** (grid resets on session change) |
| Heading frame (forward, lateral) | `HeadingFrame`, planner raster | planning relative to where the camera points |
| View points | `OverlayProjection` (upright → view), `GroundOverlayProjection` (world → view, near-plane clipped) | drawing |
| Place-local / geospatial | not used by Lens | indoor-platform |

## 3. Components (new files)

| Component | File | Notes |
|---|---|---|
| Ground classes, connected floor, floor boundaries | `SpatialKit/Path/GroundClassGrid.swift` | `door` → doorway, `stairs` → levelChange, object labels → obstacle |
| Image-space passage | `SpatialKit/Path/ImagePassage.swift` | must keep overlapping the central 40–60 % band; ends at doorway within 2 cells; growth ≤ 1 cell/row |
| Projection, grid | `SpatialKit/Path/GroundGrid.swift` | rays < 7° below horizon / > 6 m rejected; blocking wins within a frame; 2 floor votes clear an occupied cell |
| Planner | `SpatialKit/Path/PassagePlanner.swift` | half width + 0.1 m inflation; unknown limits width sideways only; start window; end reason |
| Relevance, floor plane choice | `SpatialKit/Path/PassageRelevance.swift` | metric (distance to centre line / end point) and image-only relations; `FloorPlaneEstimator` |
| World → view | `SpatialKit/Path/GroundOverlayProjection.swift` | clipping at 0.25 m camera depth |
| Pipeline glue | `SpatialKit/Live/LiveVisionPipeline.swift` | `updatePassage`, `estimateFloor`, `setPassage` (kind change needs 2 results, blockage immediate) |
| Engine input | `SpatialKit/Live/Traversability.swift` | `passageRelation` (nil = Live 2.0 behaviour) |
| Instances | `SpatialKit/Live/InstanceExtraction.swift` | merge rule (PF-10), `contactRuns`, `mayBeGroup` |
| Renderer | `LensFeature/LiveOverlayView.swift` | path-first default + developer view |
| HUD | `LensFeature/PathHUD.swift`, `LensScreen.swift`, `LiveHUD.swift` | top bar, card, details sheet |

## 4. Honesty guards in the geometry

- Floor pixels are evidence that ground was *seen*; only `observedFloor` cells with enough clearance are feasible.
- Object bodies are never projected (they would land far behind their real position); only their contact with the floor.
- Floor seen through a glass door: not bottom-connected if separated by a frame; a passage never continues past a doorway (image) or doorway cell (metric).
- One plane per level: stairs end the passage; a ramp the model labels as floor would be projected as flat — distances on it are approximate and slope is never inferred (limitation, 10 §1).
- Tracking not normal → no passage drawn (`frame.passage = .unavailable`), card says "Tracking limited".
- A disappeared object stays occupied until its cells are seen as floor twice, or expires to unknown — never to free.

## 5. Performance design (to be measured on the phone)

Per inference: class grid ≈ 112 × 149 cells × 9 samples (~150 k lookups), projection of ~4 k cells + boundaries, grid filter, one 65 × 61 raster with two distance passes and one Dijkstra. All on the main actor after inference (same as Live 2.0 tracking). The overlay does two short polylines per AR frame. **No phone measurement exists yet**; the metrics recorder (Live 2.0) records model ms, end-to-end ms and camera FPS — run the device checklist (09 §3). If the main-thread cost shows up in camera FPS, move `GroundClassGrid` + projection to the engine queue (planned, not done).
