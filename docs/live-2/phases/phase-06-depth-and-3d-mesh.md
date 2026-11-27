# Phase 06 — Optional LiDAR depth and 3D surface highlighting

**Priority:** P2 · **Status:** NOT STARTED (deferred) · **Updated:** 2026-11-28

**Why deferred.** The only available device (iPhone 13) has no LiDAR; nothing could be tested. The core live path works on Tier B.

**Existing capability.** `ARSessionController` already enables `sceneDepth` + mesh reconstruction + occlusion on LiDAR devices; `LiveFrameContext.hasSceneDepth` is recorded.

**Plan when a LiDAR phone is available.** Sample `smoothedSceneDepth` (+ confidence) inside each track's mask at the depth map resolution (scaled intrinsics, `CameraIntrinsics.scaled`); unproject valid samples to world; use them for the ground relation (replacing two raycasts) and for height/occupancy; colour only mesh faces whose vertices fall inside the unprojected mask points; drop mesh association when the track moves. Never colour occluded or unobserved surfaces; label "2D overlay" vs "measured surface" in the UI.
