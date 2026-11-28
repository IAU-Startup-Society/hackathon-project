# Phase 00 — Audit and direction

| | |
|---|---|
| Scope | Repository, rules, other sessions, baseline screenshots, references, direction |
| Status | **Done** (2026-11-28 02:10–02:45) |
| Outputs | [01](../01-ux-audit-and-screen-inventory.md), [02](../02-reference-research-and-design-direction.md), [03](../03-design-system.md) §1 contrast table |

## Tasks and evidence

| Task | Evidence |
|---|---|
| Read rules | `~/.claude/CLAUDE.md` (Valiant PR flow does not apply to this repo), [PARALLEL-WORK.md](../../accesslens/PARALLEL-WORK.md) (one checkout, `main`, pathspec commits, no stash/reset, per-session simulator and DerivedData) |
| Coordinate | Messages exchanged with `hackathon-11` (Path First: owns `LensFeature/`, `SpatialKit/`) and `hackathon-19` (Indoor/360°: owns `TourFeature/`, `RouteFeature/`); scope agreed in writing — see [07 §1](../07-roadmap.md) |
| Baseline | 57 founder screenshots (02:02–02:21) reviewed at full resolution; a fresh simulator baseline was not possible at 02:30 because the shared tree did not compile (another session's in-progress `TourViewerModel` switch) |
| Code audit | Explore, Place, Tour viewer/entry, Lens screen, Profiles, Capture, Me, DesignSystem read in full |
| References | Reachype screenshots sampled (palette confirmed); Apple HIG pages unreadable via fetch (recorded); ikas copy/CTA structure only |
| Constraints | iOS 18.0 deployment target (Phase 01 ADR-009), Xcode 26.4 / iOS 26.4 SDK, iPhone 13 class target size (390×844 → simulator "iPhone 17e") |

## Exit check

Screen inventory ✅ · reference register with limits ✅ · baseline (founder screenshots) ✅ · direction and sequence ✅
