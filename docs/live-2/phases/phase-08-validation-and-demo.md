# Phase 08 — Validation, performance, demo readiness

**Priority:** P0 · **Status:** automated checks DONE; device validation NOT DONE · **Updated:** 2026-11-28

**Done.** Backend 244/244, contracts 13/13, SpatialKit 86, LensFeature 29, APIClient 45, Domain 27, Capture 13, Profile 21; app builds with the model; Simulator photo-mode UI test on 3 real frames (05).

**Evaluation set.** 9 real T Blok frames from earlier phone captures (people excluded from cloud use; two cropped to remove partial people). Not annotated with reference masks → no IoU/precision/recall claims. Needed: 20–30 consented frames with the matrix in the master brief (chair centre/edge, multiple chairs, bag, luggage, box, cart, stairs, ramp, threshold, low obstacle, moving/removed objects, lighting, LiDAR vs non-LiDAR).

**Device validation.** Checklist in 05 §4 and 07 §4; demo script in 07 §3. Two consecutive clean device runs required before the demo.

**Stabilisation pass (2026-11-28).** Labelled set added (`docs/live-2/eval/`), harness runs the shipping code on the Mac; device recorder + `device-run.sh` / `pull-metrics.sh` ready; signed Demo build succeeds; backend 250, package 290 tests pass. Device validation: **not done** (phone unavailable).
