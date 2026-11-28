# 02 — System integration

What was checked in code (read-only) and against the running server. "Integrated" = wired end to end in the current tree; not a device claim.

| Link | Evidence | Result |
|---|---|---|
| One accessibility profile everywhere | `AccessLensApp.swift:24` injects `.environment(\.activeProfile, dependencies.profiles)`; read by `ExploreView`, `PlaceDetailView`, `RoutePlannerView`, `RouteNavigationView`, `LensScreen` | ✅ integrated — single source |
| Place → AccessView tour | `ExploreTab.swift` passes `TourEntryView` / `RouteEntryView` into `PlaceDetailView(extraSections:)`; route steps open the tour at their stop (`RouteTourStopItem`) | ✅ integrated |
| Place → AccessPath | `RouteEntryView(placeID:)` in place detail; server returns graph + coverage for T Blok and the fixture | ✅ integrated, API-verified on :3310 |
| AccessCapture → checkpoints/connections | `CaptureFlowModel.createCheckpoint`, `addConnection` → `POST /places/{id}/checkpoints`, `/connections` | ✅ integrated |
| AccessCapture → routing | connections are drafts until a graph version is published; **no app screen publishes** | ⚠️ gap → `pnpm graph:publish` (CLI, through the API, contributor-only) |
| AccessCapture → measurements | API exists (`POST /v1/observations/{id}/measurements`), no UI | ⚠️ gap, documented |
| Temporary barrier reports → routing | integration test "a report from one client changes another client's route; confirmation, duplicates, notes and resolution" | ✅ automated |
| Live Lens → backend | `/v1/live/frames` live on :3310 (401 without token), prompt `live-2026.11-2` in the rebuilt server | ✅ server side; device ⏳ |
| Lens camera lifecycle | `LensScreen` `.onDisappear` + `scenePhase` → `pipeline.pause()` / `ARSessionController` `session.pause()` | ✅ code |
| Identifiers | route steps carry `checkpointId` + `tourStop {tourId,nodeId}`; graph edges carry `connectionId`; same UUIDs as capture | ✅ contract (`indoor.ts`) |
| Firebase | none in the tree | ✅ not introduced |

No second router, camera pipeline or profile store was added.
