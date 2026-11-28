# 01 — Repository and integration audit

> Inspected 2026-11-28 03:28–03:45 by session `hackathon-8f` (final integration). Read-only except where stated in [STATUS](STATUS.md).

## 1. Repository

| Item | State |
|---|---|
| Checkout | `~/dev/hackathon`, branch `main`, remote `IAU-Startup-Society/hackathon-project` |
| Ahead of `origin/main` | 12 commits before this session (`3c58102` … `cca77cf`, Live 2.0 → Path First → Indoor platform), **13** after `560ae6b` — none pushed (push needs the founder) |
| Worktrees | one (no extra worktrees, per the founder's no-worktree rule) |
| Uncommitted | 26 modified + 4 untracked paths, **all owned by the UI-redesign session `hackathon-fe`** (DesignSystem, Explore, Place, Profile, Capture views, LensScreen/CloudConsent chrome, app target Me/Language, UI tests, `docs/ui-redesign/`). It said it would commit them within ~30–45 min of 03:30. Not touched. |
| Backend tree | no uncommitted changes from anyone (so the backend test run covers exactly HEAD) |
| **Recheck 03:47** | Redesign batch 1 committed as `876dc73` (46 files). Still uncommitted: redesign batch 2 (TourFeature entry/viewer + strings + tests) and `scripts/live-eval/device-run.sh`. `main` is **18 commits** ahead of `origin/main`. |
| **Recheck after redesign finished** | Redesign fully committed: `876dc73`, `cf97bc5` (tour entry "Explore inside", immersive dark viewer, marker overlap), `50b45eb` (AX pin card, screenshots, validation records). `hackathon-fe` reports nothing of its own left uncommitted. Only uncommitted path: a 1-line change in `scripts/live-eval/device-run.sh` (not this session's; left alone). `main` **23 commits** ahead of `origin/main`. |
| Bisect warning | Per `hackathon-fe`: commits from `381077c` up to (not including) `876dc73` do not compile on their own — `381077c` picked up then-uncommitted LensScreen chrome that needs DesignSystem additions from `876dc73`. Build `876dc73` or later. Not rewritten (no history rewriting). |

## 2. Sessions (ListAgents 03:30)

| Session | Area | State |
|---|---|---|
| `hackathon-fe` | UI redesign (Apple × ikas × Reachype) | **busy** — simulator `AL Redesign (17e)`, DerivedData `DerivedData/ui` |
| `hackathon-11` | Path First Lens | idle |
| `hackathon-19` | Indoor platform / AccessPath / tour viewer | idle (released TourFeature to the redesign session) |
| `hackathon-8f` (this) | final integration, QA, release docs | own simulator `AL Final (17e)` `88ECADF2-…`, DerivedData `DerivedData/final*` |

Ownership rules: [docs/accesslens/PARALLEL-WORK.md](../accesslens/PARALLEL-WORK.md).

## 3. Runtime

| Process | Port | Notes |
|---|---|---|
| Shared device server `node dist/main.js` | 3310 | Was a 01:52 build **without the indoor module** (graph/routes/reports → 404). Rebuilt and restarted 03:3x after a green whole-tree `pnpm typecheck` + test run; same command, same log `var/device-server-3310.log`. |
| ngrok | → 3310 | `publisher-facing-congrats.ngrok-free.dev`, left untouched |
| `pnpm dev --watch` (pid 57038) | — | hackathon backend dev watcher, not listening; left alone |
| Postgres (Docker) | 5433 | dev DB, 9 migrations applied incl. `0008_indoor_platform`; no pending migration |
| Other `:3306/:3307/:5432/:3340` | — | other projects; not touched |

## 4. Integration dependencies and risks

| Risk | Evidence | Status |
|---|---|---|
| Phone hitting a server without indoor endpoints | dist had no `indoor/` | **fixed** by restart |
| Captured connections never reach routing | routing reads only published graph versions; no iOS screen calls `POST …/graph/publish` | **mitigated**: `pnpm graph:publish` (`560ae6b`); in-app publish button is a follow-up for the capture owner |
| No in-app measurement entry | `createMeasurement` exists in APIClient, no view uses it | documented; API workflow in [05 §7](05-t-blok-field-survey.md#7-part-b--at-the-mac-afterwards) |
| Redesign touching LensScreen while Path First is idle | `LensScreen.swift`, `CloudConsent.swift` modified by `hackathon-fe` | coordinated: chrome only, per its message |
| Full iOS suite cannot run in this session | Xcode requires the OpenAPIGenerator build plugin to be trusted; `-skipPackagePluginValidation` was denied by this session's permission policy | **blocked here** — see [04](04-ios-validation.md) |
| Redesign UI test contrast failure | `DerivedData/ui` result 03:34: `testCreateProfileFromTemplate()` "Contrast failed" | owned by `hackathon-fe`, documented in `docs/ui-redesign/08` |
