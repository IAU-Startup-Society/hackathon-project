# Phase 07 — AccessMap, AccessView and verification integration

**Priority:** P1 · **Status:** minimal integration DONE; no new map/tour features · **Updated:** 2026-11-28

**Done / preserved.**
- Live detections are ephemeral: never stored server-side, never published, not counted in place scores.
- Deliberate path unchanged: **Capture for review** (former Analyze) → reviewed findings → save to place (existing capture flow, checkpoints, verification). Existing tests for Capture/Domain/Profile/APIClient pass.
- Temporary vs structural is in the live contract (`kind`); the reviewed flow keeps its existing temporal classes.

**Not done.** Pre-filling a reviewed finding from a live track (category, mask crop as evidence); expiry/recheck policy for temporary findings beyond what Phase 02/03 already store; tour hotspot reuse. No shared/persistent anchors (session-local coordinates are not transferable).
