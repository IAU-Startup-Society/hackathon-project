# AccessLens 3.0 path first — STATUS (single progress reference)

> **Last updated:** 2026-11-28 · **Physical-device verification: NONE.** The iPhone 13 (iOS 26.6, no LiDAR) showed as *unavailable* in `xcrun devicectl list devices` the whole session.
> Branch: `main` (this repository works on `main`, commits by pathspec; **not pushed** — pushing needs the founder's go-ahead).

## 1. Phase status

| Phase | Status | Verified at level |
|---|---|---|
| 00 Audit and baseline | ✅ done | code, replay, screenshots, research |
| 01 Path-first perception + HUD | ✅ implemented | unit, replay, Simulator build — **phone ⏳** |
| 02 Ramps + positive features | ✅ prompt v2 + UI | unit, Gemini run (6 frames) — **ramp recall ❌ no ramp frames** |
| 03 Geometry + local planner | ✅ implemented (depth deferred, PF-02) | unit |
| 04 Ground-aligned indicator | ✅ implemented | unit (projection/clipping) — **phone ⏳** |
| 05 AccessPath (mapped routing) | ↪ owned by the indoor-platform session ([docs/indoor-platform/](../indoor-platform/)) | — |
| 06 Validation | ◐ automated done; phone blocked | see 08 |
| 07 Post-hackathon | 📝 documented | — |

## 2. What changed (user-visible)

- Lens shows **one dashed line on the floor** along the observed candidate passage and a stop bar where it ends (dotted white = floor not seen further; red = object/person/stairs; orange = doorway/narrowing). No filled masks, no outlines of furniture beside the passage (founder request: *"genel bir belirteç"*). Developer toggle restores the diagnostic masks.
- At most **one** relevant object (in or at the end of the passage), marked where it meets the floor.
- **One top bar** (status · readable profile · pause · options), **one card** (title, one line, relevant object, first helpful feature, "Observed candidate — not a verified route"), **details sheet**. AR/Photo moved into options. "Findings (n)" → **"Review (n)"** (saved for review ≠ live).
- **Wheelchair (default)** when no profile is active; template names instead of "Profil 2".
- Cloud prompt **`live-2026.11-2`**: ramps/step-free transitions first-class; ramp candidates shown as "Ramp candidate on the left — slope and width not verified" (side only while the camera has barely turned).
- Haptic/spoken notice only on candidate ↔ blocked changes (≥ 4 s apart).

## 3. Root causes: confirmed vs open

| | Confirmed (evidence) | Open |
|---|---|---|
| No path shown | no ground representation existed (code) | — |
| Side-object noise | heading-band relevance (code, screenshots) | phone check D2 |
| Merged chairs | semantic model (model output); the extractor merge rule was neutral on the labelled set (eval) | — |
| Door masks | `door-stuff` is a stuff class (COCO categories; replay: up to 64 % of a frame) | glass behaviour on the phone (D5) |
| Ramps missed | no ramp label on device; obstacle-first prompt (prompt text) | v2 ramp recall (no frames) |
| Clutter | duplicated HUD layers (code, screenshots) | phone look and feel |

## 4. Commands and outcomes (2026-11-28)

| Command | Outcome |
|---|---|
| `xcodebuild -scheme PathFirst … test` (SpatialKitTests + LensFeatureTests) | **128 + 41 pass** |
| `xcodebuild -scheme AccessLensKit-Package … test` | 02:16 baseline ≈290 pass; later runs blocked by other sessions' in-progress targets (not mine) |
| `xcodebuild -project AccessLens.xcodeproj -scheme AccessLens … build` | **pass** |
| UI `testTabsExploreListAndBuildBadge` | **fail** — accessibility audit "Text clipped" on Explore's 'Set your needs' (UI-redesign session's uncommitted Explore work) |
| UI `testLensFindingDetailMeasurementAudits` (photo mode → review tray → finding detail → measurement, with accessibility audits) | **pass** (71 s) on a private simulator *AL PathFirst 17e*, after moving the details sheet off the root view. Earlier attempts on the shared iPhone 17e failed (tray did not open) or restarted with 0 tests while another session ran UI tests on the same simulator — the cause of the earlier failure is not separable |
| UI `testTabsExploreListAndBuildBadge` (rerun) | **fail** — contrast audit in Explore (UI-redesign session's uncommitted work), not Lens |
| `pnpm typecheck` · `vitest test/unit` · live tests (private DB) | **pass · 97 pass · 27 pass** |
| `scripts/live-eval/run-eval.sh` | 37 predictions, 63 % / 79 % recall, 0 FP (same before/after) |
| `scripts/path-first/replay.sh` (61 frames) | see 08 §2 |
| `live-v2-compare.ts` (6 frames, 12 calls) | 0 invented ramps; one cable missed by v2; **$0.0174** |

## 5. Manual actions for the founder

1. Connect and unlock the iPhone 13 (Developer Mode on) until `devicectl` shows it *available*; then `accesslens-app/scripts/live-eval/device-run.sh` and the checklist in [09 §3](09-demo-and-runbook.md#3-device-checklist-path-first--all-pending).
2. Restart the shared device server (3310) only when the whole tree typechecks and tests pass, so the phone gets prompt v2.
3. Capture consented ramp scenes (ramp beside stairs, isolated ramp, blocked ramp, flat corridor with lines, threshold) — no bystanders.
4. Decide whether to push `main` (local commits only).

## 6. Next highest priority

Phone run D1–D3 (corridor, side furniture, chair in the aisle) with the metrics recorder.

## 7. Coordination (other sessions on this checkout)

- **Indoor platform** (hackathon-19): owns AccessPath routing, `RouteFeature`, `Domain/Indoor.swift`, contracts `indoor.ts`, migration 0008. Renamed its `AssessmentState` to `RouteAssessmentState` after a clash with SpatialKit.
- **UI redesign** (hackathon-fe): owns DesignSystem token values, Explore/Place/Profile/Capture views and the app target; restyles LensFeature chrome under the agreed rules (PathHUD logic/wording, identifiers, single floor indicator, "Review (n)", lime = `Color.al.accent`). `LensScreen(onExit:)` + **Close** (`lens.close`) exist; the tab bar is **not** hidden (existing UI tests navigate through it) — hiding it is an open founder decision in docs/ui-redesign/STATUS.md.
- **Commit-scope slip (2026-11-28):** `381077c` committed the whole `LensScreen.swift`, which by then also contained the UI session's uncommitted chrome hunks; between `381077c` and `876dc73` HEAD did not compile on its own (missing `Color.al.cameraScrim`). `876dc73` (UI session) fixes it. History was not rewritten (no force). Lesson: re-check `git diff` of every pathspec file right before each commit, not only the first.
- No PlaceFeature entry point from this work: mapped routing lives in the indoor platform's `RouteFeature`.
