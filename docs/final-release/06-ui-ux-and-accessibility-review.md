# 06 — UI/UX, Lens and accessibility review

## 1. Redesign coordination

The consumer redesign (Apple × ikas × Reachype; canvas `#FCFCFA`, surface `#FFFFFF`, ink `#171916`, accent `#C7F36B`) is **in progress in session `hackathon-fe`** and was uncommitted during this session. Its docs are in [docs/ui-redesign/](../ui-redesign/README.md); its validation and screenshot review is its own `08`. This session did **not** edit DesignSystem or any screen, did not take screenshots (its simulator was in use, and no app build was possible here, see [04](04-ios-validation.md)), and did not loosen UI-test audit policies (the owner asked for that).

Open UI items known on 2026-11-28 (owner: `hackathon-fe`): contrast audit on text partly under iOS 26 nav/tab bars after scrolling (`testCreateProfileFromTemplate`), "Text clipped" on *Set your needs* in Explore, `testTextTourAtAX3` contrast in the tour viewer. **Re-run the UI tests after its commit** — that is the release gate for these.

## 2. Live Lens / Path First — checked in code

| Requirement | Evidence | Status |
|---|---|---|
| Old frames dropped, not queued | `LiveVisionPipeline` keeps one `inFlight` frame; new frames skipped while busy | ✅ code |
| One cloud request at a time, back-off | `CloudFusion.inFlight` + `blockedUntil`; server 429 → `Retry-After` | ✅ code + backend tests |
| Camera released on leaving | `LensScreen` `.onDisappear`, `scenePhase` → `pipeline.pause()`; `ARSessionController` `session.pause()` | ✅ code; device ⏳ |
| Path never into unseen space | `PassagePlanner`: unknown cells never traversed; end reason `notObservedFurther` vs `narrowing` | ✅ code + 128 SpatialKit tests (path-first session) |
| One indicator, no masks | dashed floor line + at most one relevant object; diagnostic masks behind the developer toggle (founder decision) | ✅ code; look-and-feel ⏳ device |
| Candidate ≠ route | card copy "Observed candidate — not a verified route" | ✅ copy |
| Local detections without cloud | on-device DETR; status "Live · on-device only" | ✅ code; airplane test ⏳ |

## 3. Ramp recognition — what can and cannot be claimed

- The on-device model (DETR ResNet-50, COCO panoptic labels) has **no ramp class**. Ramps can only come from the cloud prompt `live-2026.11-2`, shown as "Ramp candidate … slope and width not verified".
- Prompt v2 was run on 6 real people-free frames with **no ramp in them** (path-first 08). **Ramp recall is unmeasured.** Do not say "it detects ramps".
- Repeatable check already in the repo: `accesslens-backend/src/scripts/live-v2-compare.ts <framesDir>` (v1 vs v2 through the production adapter, ≈ $0.0014 per call).

**Frames to capture (consented, no faces, kept outside git in `accesslens-backend/var/eval/live/frames/`):** 10 ramps (5 straight, 2 with a turn, 2 curb ramps, 1 portable), each from the bottom at chest height and at seated height (~0.9 m); 5 stairs-next-to-ramp scenes; 5 flat corridors that must **not** produce a ramp (false-positive control); 3 single steps/thresholds. The T Blok B1 ramp (C3 in [05](05-t-blok-field-survey.md)) is the first one. Record per frame in a sidecar JSON: what is truly there (ramp/stairs/none) and the side; then run the compare script and report recall and false positives separately.

## 4. Accessibility checks still to do (device or after redesign commit)

VoiceOver order on Place → Route → Navigation; largest Dynamic Type on route steps and Lens card; Reduce Motion on the passage line fade; Dark Mode contrast for the accent on surface (accent is a selection colour, never a verdict — redesign rule 2); long Turkish strings in route reasons ("Bu noktalar haritalanan verilerde henüz bağlı değil").
