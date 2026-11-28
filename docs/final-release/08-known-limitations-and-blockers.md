# 08 — Known limitations and blockers

Separated into *missing real-world data* (not a software defect) and *software/environment*.

## 1. Missing real-world data

| Item | Effect | Next step |
|---|---|---|
| T Blok: 2 of ~8 needed connections recorded; 4 checkpoints isolated | entrance → classroom 19 = "not connected" | survey [05](05-t-blok-field-survey.md) |
| T Blok: does the elevator serve -2? | the only possible step-free route is unknown | ride it (Q6) |
| T Blok: 0 measurements (doors, ramp slope, steps) | no route can be *verified* for a wheelchair even once connected — widths show as unknown | tape measure (05 §3) |
| No genuine 360° panorama | AccessView shows ordinary photos (correctly labelled) | 360° camera, 2:1 equirectangular |
| No ramp frames | ramp recall unmeasured | 06 §3 |
| No indoor coordinates | no mapped AR arrows (by design); map is "schematic — not to scale" | out of scope for the hackathon |

## 2. Software / environment

| Item | Severity | Status |
|---|---|---|
| No in-app "publish map version" | P1 workflow | CLI `pnpm graph:publish` added; in-app button = follow-up for the capture owner |
| No in-app measurement entry | P1 workflow | API only (05 §7) |
| Full iOS suite not run this session (plugin trust; skip flag denied by permission policy) | P0 for release confidence | founder runs the command in [04 §1](04-ios-validation.md) |
| Redesign uncommitted during this session | P0 integration | **resolved** — committed `876dc73`, `cf97bc5`, `50b45eb` |
| 4 UI-test audit failures: contrast of text under iOS 26 top bars (place → tour, profile editor, text tour AX3, Lens finding detail) | P1 | **founder decision**: fix the layouts or accept the system-bar finding (ui-redesign/08 §3); audit policy unchanged |
| iPhone 13 unavailable | P0 for demo | connect and unlock |
| Tunnel not reachable from the Mac itself | info | test from the phone (worked over mobile data on 2026-11-27) |
| 13 local commits not pushed | info | push needs the founder |
| Physical-device verification of Lens 2.0, Path First, AccessPath, viewer | — | **none yet** |
