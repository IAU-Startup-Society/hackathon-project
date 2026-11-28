# 08 — Test and performance report

> 2026-11-28. Levels: **unit** (deterministic, synthetic), **replay** (shipping code on real frames on a Mac M4), **Simulator** (iPhone 17e, iOS 26.4), **Gemini run** (real API calls), **phone** (none — the iPhone 13 was "unavailable" in `devicectl` all day). Simulator and Mac numbers are not phone numbers.

## 1. Automated tests

| Suite | Before | After | Notes |
|---|---|---|---|
| iOS package, all targets (iPhone 17e) | ≈290 pass (02:16) | not re-runnable as a whole at the end: other sessions' in-progress targets (ExploreFeature redesign, RouteFeature, TourFeature) failed to compile at times | my targets run in isolation below |
| SpatialKitTests | 95 | **128 pass** | +25 path-first (`PathFirstTests.swift`: image passage 7, planner 11, grid 4, projection 3) + 8 audit/relevance; `LiveEvalRuleTests` still passes with the refined merge rule |
| LensFeatureTests | 32 | **41 pass** | +9 `PathHUDTests` (card wording, image-only has no metres, limited tracking, positive features: side only while aligned, doors/chairs excluded, ramps first); `profileAndOverrideDriveTheNeeds` updated for the readable label + wheelchair default (intended behaviour change) |
| Backend unit | 92 | **97 pass** | +5 prompt v2 tests (v1 safety rules kept verbatim, ramp disambiguation, ordering, codes exist in the contract) |
| Backend live tests (unit + reliability + integration on private DB `accesslens_test_pf`) | — | **27 pass** | incl. statelessness (no rows written) |
| Backend typecheck | — | **pass** | whole tree |
| App build (Simulator) | — | **pass** | whole working tree at 02:50 |
| UI: `testTabsExploreListAndBuildBadge` | passed (Live 2.0) | **fails: accessibility audit "Text clipped" on 'Set your needs' in Explore** | Explore tab is being redesigned by another session right now (uncommitted); not a Lens change |
| UI: `testLensFindingDetailMeasurementAudits` | passed | **pass** | §1.1 |

### 1.1 Lens UI test

`testLensFindingDetailMeasurementAudits` **passes** (71 s) on a private simulator after the details sheet was attached to the passage card instead of the root view (the root already presents the tray, add and onboarding sheets). Earlier attempts on the shared iPhone 17e failed at "tray opens" or restarted with 0 tests while another session ran UI tests on the same simulator; which of the two caused the failure cannot be separated. `LiveLensUITests` (photo-mode masks) needs `TEST_RUNNER_LIVE_DEMO_PHOTOS` and was not re-run; photo mode is unchanged by this work.

## 2. Replay on real frames

`scripts/path-first/replay.sh` on **61 real frames** (26 Lens keyframes + 35 capture photos from İAÜ Florya T Blok, consented per the main STATUS; several near-duplicates; outputs kept outside the repo).

| Measure | Result |
|---|---|
| Model time (Mac M4, `.all`) | median **64 ms** (not a phone number) |
| Image-space passage outcome | doorway 18 · insufficient floor 22 · level change 8 · obstacle 7 · not observed further 5 · person 1 |
| Frames with door label > 10 % of the image | 12 / 61 (max 64 %) — the door-region problem (R4) is common |
| Frames with stairs > 1 % | 11 / 61 — all ended the passage as a level change when the stairs were ahead |
| Instances | 127; "may be several" flag (final rule: chairs only, ≥ 2 foot runs, region ≥ 1.6× wider than tall) — see the unit tests; the replay count of the earlier, looser rule (10, incl. doors/tables) is not representative |

Qualitative check of the diagnostic images (corridor, lab with two chairs, elevator door, descending stairs): the connected floor, floor-boundary classes and passage end matched what is visible; the elevator "door" region covered the doors and parts of the side panels with holes (model limitation). Insufficient floor = photos aimed at walls/doors/signs (expected for capture photos).

## 3. Live prompt v1 vs v2

`src/scripts/live-v2-compare.ts`, model from `GEMINI_MODEL`, 6 people-free frames, need `step_free_required`, one run per prompt per frame (non-deterministic). 12 calls, estimated **$0.0174** total.

| Frame | v1 `live-2026.11-1` | v2 `live-2026.11-2` |
|---|---|---|
| broom-corner | other_object edge/narrow · door away | door edge/positive · other_object edge/narrow |
| chairs-lab | threshold in/level · chair edge/narrow · chair away | threshold in/level · chair edge/narrow · chair away ×2 · table away |
| chairs-walkway | chair edge ×2 · table away · **cable in/trip** · threshold in/level | threshold edge/level · chair away · chair edge/narrow — **cable missed** |
| corridor | threshold in/level | threshold in/level |
| elevator | door edge/narrow · sign away | door edge/positive (not named elevator) |
| stairs | stairs in/level · handrail ×2 positive | stairs in/level · handrail ×2 positive |
| **invented ramps** | 0 | **0** |
| latency | 1.6–4.1 s | 1.0–1.6 s (single run; not a performance claim) |

Reading: v2 kept level changes and handrails, did not hallucinate ramps on flat floors/tiles, and was less eager to mark side chairs "in walkway"; it missed one cable once. **Ramp recall is not measured — there is no ramp frame.**

## 4. Labelled on-device evaluation (11 frames)

| Rule | Predictions | Recall strict (IoU ≥ 0.3) | Recall lenient | False positives |
|---|---|---|---|---|
| Live 2.0 merge rule (`AL_MERGE_OVERLAP=0`) | 37 | 63 % | 79 % | 0 |
| Path-first merge rule (PF-10) | 37 | 63 % | 79 % | 0 |

Neutral on this set: the merged chairs in the founder's screenshot come from the semantic model itself (R3a). The set is small (19 scored objects, one annotator, rules tuned on it).

## 5. Not measured (and why)

| What | Why | How |
|---|---|---|
| Floor-line alignment, stability, latency, FPS, thermal on iPhone 13 | phone unavailable | 09 §3 D1–D10 + metrics recorder |
| Passage false-clear / false-blocked rates | needs annotated real scenes with measured widths | small tape-measured set, never by asking anyone to traverse |
| Ramp recall/precision | no ramp frames | collect consented ramp scenes |
| Cloud cost in production | no phone run | provider usage in logs during device run |
