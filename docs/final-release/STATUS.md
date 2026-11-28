# STATUS — final release

> **Updated:** 2026-11-28 · session `hackathon-8f` · **Physical-device verification: NONE** (iPhone 13 *unavailable*).

## 1. In one minute

- **Backend:** 333 tests pass (264 app + 56 engine + 13 contracts), typecheck and build clean. Shared server **:3310 rebuilt and restarted** — the phone now gets the indoor (graph/routes/reports) and live endpoints. Live smoke test OK.
- **Routing is honest:** T Blok entrance → classroom 19 = "not connected" (map incomplete); fixture = verified routes that differ by profile.
- **New:** `pnpm graph:publish` — without it, connections captured in the app never reached routing (no app screen publishes a map version).
- **iOS:** not tested by this session (Xcode plugin-trust gate; the skip flag was denied by the permission policy). Other sessions' results are cited, not re-verified.
- **Redesign:** committed (`876dc73`, `cf97bc5`, `50b45eb`). Its owner reports 195 unit tests pass and UI audits 4 pass / 4 fail (all contrast under iOS 26 top bars, founder decision).
- **T Blok:** field survey ready ([05](05-t-blok-field-survey.md)); 6–7 connections, elevator to -2 and all measurements missing.

## 2. By verification level

| Task | Impl. | Integr. | Auto-tested | Simulator | Device | Notes |
|---|---|---|---|---|---|---|
| Backend suite | ✅ | ✅ | ✅ 333 | — | — | [03](03-backend-validation.md) |
| :3310 restart | ✅ | ✅ | ✅ smoke | — | ⏳ via tunnel | [01 §3](01-repository-and-integration-audit.md) |
| `graph:publish` | ✅ | ✅ API | dry run ✅, `--yes` not executed | — | — | `560ae6b` |
| Profile shared across features | ✅ | ✅ code | — | — | ⏳ | [02](02-system-integration.md) |
| Lens lifecycle / frame dropping / unseen space | ✅ | ✅ code | other sessions | other sessions | ⏳ | [06 §2](06-ui-ux-and-accessibility-review.md) |
| Ramp recognition | prompt only | ✅ | prompt tests | — | ❌ no frames | **known limitation** |
| iOS full suite | — | — | ❌ blocked here | — | — | [04](04-ios-validation.md) |
| UI redesign | ✅ | ✅ committed | owner: 195 unit ✅, UI audits 4/8 | owner | ⏳ | 4 contrast findings = founder decision |
| In-app map publish / measurements | ❌ | — | — | — | — | **deferred** (follow-up) |
| T Blok survey | doc ✅ | — | — | — | on site ⏳ | **blocked on field work** |
| Demo runbook | ✅ | — | — | — | rehearsal ⏳ | [09](09-hackathon-demo-runbook.md) |

## 3. Commands run (outcomes)

`pnpm typecheck` ✅ · `pnpm exec vitest run` 264/264 ✅ · engine `vitest run` 56/56 ✅ · contracts 13/13 ✅ · `pnpm build` ✅ · restart `pnpm start` on 3310 → `/v1/health` ok, graph/live 401 ✅ · `xcodebuild test -scheme AccessLens` ❌ plugin gate · `devicectl list devices` → iPhone 13 unavailable.

## 4. Git

Local commits by this session: `560ae6b` (graph:publish), `9da42dd` and `4249f79` (this folder). Redesign landed as `876dc73`, `cf97bc5`, `50b45eb`; only a 1-line `device-run.sh` change (another session's) is uncommitted. `main` is 23 commits ahead of `origin/main`; nothing pushed. Commits `381077c`…`876dc73^` don't compile alone — build `876dc73` or later.
