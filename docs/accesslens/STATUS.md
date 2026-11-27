# STATUS

> **Last updated:** 2026-11-27 · **Current phase:** 01 — Foundation (**DONE** — exit gate passed with the real pilot place, see §8) · Phase 00 DONE · Phases 02–04 need founder approval

## 1. What was actually done in the planning run (2026-11-27)

- **Inspected (read-only):** the repository and the development Mac. No files were changed outside `docs/accesslens/`; nothing was installed, initialised (no `git init`), provisioned or deployed.
- **Researched (desk research only):** seven tracks — market/users, SDGs/statistics/standards/Turkish law, Apple platform, AI providers/detection, backend/geodata/costs, panoramas/3D/indoor standards, privacy/trust. Key AI-provider claims (Gemini box format and prices; Claude coordinate guidance) were spot-checked on official pages. 300+ sources registered in [18](18-source-register.md).
- **Written:** 19 domain documents, this status file, the README and 9 phase files under `docs/accesslens/`.
- **Computed:** WCAG contrast ratios for the proposed palette ([04 §6–7](04-ux-and-design-system.md#6-status-language-colour-and-iconography)).
- **Checked:** relative links and heading anchors across all files with a script (see §5).

## 2. Verified environment facts (inspected 2026-11-27)

| Item | Value |
|---|---|
| Repository | `/Users/furkanerol/dev/hackathon`: empty at inspection; since then a git repository with remote `IAU-Startup-Society/hackathon-project` (`main`) and top-level `accesslens-app/`, `accesslens-backend/`, `docs/` |
| Mac | macOS 26.5.1 (25F80), Apple M4, 16 GB RAM |
| Xcode | 26.4 (17E192); SDKs iOS 26.4 / visionOS 26.4; iOS 26.4 simulator runtime; Swift 6.3; bundled swift-format 6.3 |
| Paired device | iPhone 13 (iPhone14,5), **no LiDAR**, state "unavailable" (not connected); iOS version currently unknown (reported iOS 26.6 when last connected in June 2026, per Apple research) |
| Node / package managers | Node v24.22.2, npm 11.8.0, pnpm 11.9.0 (yarn via Corepack, bun absent) |
| Docker | CLI 29.5.2; **daemon not running** |
| PostgreSQL | psql 17.10 (Homebrew); **a server is listening on port 5432** — do not touch it; use 5433 |
| Other tools | gh 2.93, git 2.50.1, Homebrew 6.0.11, Python 3.11, xcodegen 2.45.4, cloudflared 2026.5.1, ngrok 3.39.5, ffmpeg 8.1.2; not installed: swiftlint, tuist, exiftool |
| Current Apple releases (docs) | Xcode 27.2 (needs macOS 26.6+), iOS 27.2.1 |

## 3. Not verified (do not claim)

- Nothing about AR placement, latency, AI accuracy, cost per analysis in practice, tour performance or app accessibility has been measured — **all numbers in [11 §7](11-testing-and-evaluation.md#7-prototype-acceptance-targets) are targets**.
- Whether Xcode 26.4 can deploy to the iPhone 13 today (depends on its iOS version).
- Contents of paywalled standards (TS 9111, ISO 21542, EN 17210); current revalued fines; TÜİK 2025 definitions.
- Trademark availability of any product or module name.
- Any legal conclusion (KVKK, GDPR, geodata regulation) — questions are listed for counsel.
- Information needs of stroller users and people with limited stamina (thin evidence).

## 4. Decisions needing founder approval

**Accepted by the founder on 2026-11-27:** ADR-002, 003, 004 (Drizzle), 005 (Gemini), 009 (iOS 18.0), 015 — Phase 01 is approved to start. **Still open:** ADR-018 (names — "AccessLens"/"AccessMap" collisions), ADR-020 (privacy posture) and the remaining recommended ADRs ([17 §1](17-decisions-and-open-questions.md#1-decision-index)).

## 5. Documentation checks

| Check | Result |
|---|---|
| Relative links and anchors | See the script result recorded below |
| Phase task statuses | Phase 00 DONE except founder review; Phases 01–08 NOT_STARTED |

Link check result (2026-11-27, script with GitHub heading-slug rules): **406 relative links in 30 files, 0 broken** after fixing 2 anchors. Stale-term scan done (retention values, OpenAPI version, ORM).

## 6. Kickoff facts (fill in at the start of the hackathon)

| Fact | Value |
|---|---|
| Time until judging | — |
| Team members and roles | — |
| iPhone models and iOS versions; LiDAR available? | iPhone 13 (iPhone14,5), **iOS 26.6**, no LiDAR (Tier B); Developer Mode on; read with `devicectl` 2026-11-27 (re-read 21:40: connected, paired, iOS 26.6). iPhone 15 and iPhone 18 Pro Max: **deferred by the founder (2026-11-27)** — not connected, iOS versions unknown; Phase 02 device work uses the iPhone 13 (Tier B) for now. **Do not update to iOS 27 before the demo** (Xcode 26.4 cannot deploy to it) |
| Xcode used; blank app runs on device? | Xcode 26.4 (17E192), team `5YRAHLWP5R` (Individual), automatic signing. **Yes** — 2026-11-27 19:16 a blank SwiftUI app (iOS 18.0 target) was built, installed and launched with `devicectl`; founder confirmed the text on screen. Required: Xcode account re-login and accepting the updated Program License Agreement |
| AI provider key (paid tier) and budget cap set? | Not yet — founder is re-checking the provider choice; fixture provider meanwhile (ADR-005 unchanged) |
| Hosting: deployed URL or tunnel | Tunnel (`cloudflared` quick tunnel) — founder decision 2026-11-27 |
| Branch strategy | Commit directly to `main` (small path-scoped commits, no history rewrite, no force push; pushes approved by the founder) — founder decision 2026-11-27 |
| Pilot place data | **İAÜ Florya Kampüsü — T Blok**, floor -2, classroom 19 (the founder first named the Mor Salon, then switched to classroom 19). Coordinate 40.989583, 28.796667 from the founder's iPhone Compass app inside the building at floor -2 at 20:12 (40°59′22–23″ N, 28°47′48″ E over four readings); stored as `gps_capture`, accuracy 50 m (indoor reading, not verified against an outdoor fix). Entrances not yet named |
| Capture permission (who, where, when) | Founder states permission exists for filming at İAÜ Florya T Blok, floor -2, classroom 19 (2026-11-27). **Granted by:** İAÜ Rectorate (Rektörlük), **written**, as part of the event — founder statement 2026-11-27 (the document itself is not in the repository; scope beyond "the event" not stated). Still no identifiable people in frames |
| 360° camera available? | **No** (founder, 2026-11-27) — P04-T08 (360° viewer) skipped; photo walkthrough only |
| Pitch format and language | — |

## 7. Next recommended action

1. **Founder:** approve the push of the Phase 01 commits, then approve starting Phases 02–04.
2. **Founder:** decide the AI provider (ADR-005 still Gemini) and get a paid key with a budget cap before Phase 02's live analysis.
3. After founder approval: Phases 02, 03 and 04 can start in parallel ([12 §2](12-roadmap.md#2-dependencies-and-critical-path)).

## 8. Phase 01 evidence (2026-11-27)

Commits on `main` (local; pushed only with founder approval): `279bdec` contracts v0 + engine skeleton · `adaa7ad` API walking skeleton · `1fb9b1b` iOS app shell.

| Check | How it was verified | Result |
|---|---|---|
| Device + toolchain (T01) | `devicectl` read iOS 26.6; blank SwiftUI app built with Xcode 26.4, installed, launched; founder saw the text | ✅ |
| Database (T03) | Docker image `postgres:18` + PGDG `postgresql-18-postgis-3`, arm64, `127.0.0.1:5433`; `postgis_full_version()` | ✅ PostgreSQL 18.7, PostGIS 3.7.0; port 5432 untouched |
| API tests (T04–T09, T14) | `pnpm test` in `accesslens-backend/` (unit, e2e, integration against `accesslens_test` on 5433); every response parsed with the contract zod schemas | ✅ 71/71; typecheck clean |
| Contract (T05) | `pnpm --filter @accesslens/contracts test` and `check:openapi`; generator probe package `swift build` | ✅ 13/13; `openapi.json` 3.0.3 up to date; swift-openapi-generator 1.14.4 / runtime 1.13.4 / urlsession 1.4.0 build with no generator diagnostics |
| iOS (T10–T12) | `xcodebuild test` on iPhone 17 simulator (iOS 26.4); live Debug run against the local API | ✅ package + app + UI tests (incl. accessibility audit) pass; simulator listed FX-01 through guest → Keychain → bearer → `listPlaces` |
| HTTPS (T13) | ngrok tunnel `https://publisher-facing-congrats.ngrok-free.dev` → `127.0.0.1:3310`; Safari on the iPhone over **mobile data** got `{"status":"ok"}` from `/v1/health` (Wi-Fi on the phone not tested) | ✅ via ngrok; cloudflared quick tunnel failed (edge connection reset on port 7844; SNI filtering on the Mac's network) |
| Gate run (T15) | **AccessLens Demo** build (Demo config, team `5YRAHLWP5R`) installed and launched on the iPhone 13 at 19:39; ngrok inspector shows `POST /v1/auth/guest` 201, `GET /v1/me` 200, `GET /v1/places?bbox=25.6,35.8,44.9,42.2` 200 with User-Agent `AccessLens/1 … Darwin/25.6`; the founder confirmed on the phone: Explore shows "Demo fixture · Fixture Hall (FX-01)" with the "Demo fixture" label, and Me shows the "DEMO · tunnel" badge with the ngrok host | ✅ chain works end to end |
| Gate with the real place (T09, T15) | `pnpm seed` loaded the pilot place; at 20:16 the founder's screenshot of Explore on the iPhone (mobile data) shows "İAÜ Florya Kampüsü — T Blok · Education · 0 observations" without a fixture label, plus "Demo fixture · Fixture Hall (FX-01)" with the "Demo fixture" label | ✅ **exit gate passed** |
| Security smoke | Built app bundle searched for provider key prefixes; `.env` and `*.local.xcconfig` gitignored; logs show no tokens | ✅ none found |

**What the device lists:** the real place **"İAÜ Florya Kampüsü — T Blok"** (`is_fixture = false`) and **"Demo fixture · Fixture Hall (FX-01)"** (`is_fixture = true`, in open water at 40.85, 28.85, labelled in the app).

**Not verified in Phase 01:** the app on the phone over Wi-Fi; a deployed (non-tunnel) URL; anything about AR, AI, latency or accessibility on the device beyond the simulator audit.

**Carry forward (Phase 01):** base URL `https://publisher-facing-congrats.ngrok-free.dev` (in `accesslens-app/Config/Demo.local.xcconfig`); run `pnpm db:up && pnpm build && pnpm start` in `accesslens-backend/` and `ngrok http 127.0.0.1:3310`; invite codes via `pnpm invite:create` (codes are printed once and never stored in plain text); seed IDs are deterministic (FX-01 = `e8c85cf1-57ab-856b-bc34-2c197ae0461b`; T Blok = `53a2e98a-904e-8936-8ce6-27fb669542fa`). The pilot seed file `accesslens-backend/seed/pilot/pilot-place.json` is committed (founder decision 2026-11-27: the repository is private and hackathon-only).

## 9. Phases 02–04 progress

Started in parallel on 2026-11-27 under [PARALLEL-WORK.md](PARALLEL-WORK.md). Each session edits **only its own row** (exact-string edit); details and evidence go in its phase file.

| Phase | Session state | Tasks done (with evidence in the phase file) | Blocked on |
|---|---|---|---|
| 02 — Lens + AI | IN_PROGRESS | T01, T02 (backend), T03 (no live call), T04, T05, T06 — see [phase-02 §9](phases/phase-02-live-ar-and-ai.md#9-task-status-and-evidence-2026-11-27); T19 backend (`POST /v1/places`) done | — (since 2026-11-27 ~22:00 the shared `.env` has `AI_PROVIDER=gemini`, `GEMINI_MODEL=gemini-3.5-flash-lite`, founder-approved; the device server on 3310 was restarted after typecheck + 220/220 tests and reports `aiProviderId: gemini` — local `pnpm dev` runs now call Gemini too, capped by `AI_DAILY_BUDGET_USD`); checkpoint creation endpoint from Phase 04 |
| 03 — Map + AccessDNA | GATE PASSED except one device screenshot | T01–T10 DONE (engine 30/30; API 220/220; iOS simulator + iPhone 13 run 22:27 with real T Blok data in Turkish); T11 (P1) not started — see [phase-03 §9](phases/phase-03-map-and-personalization.md#9-evidence-2026-11-27) | Screenshot after switching to the walker profile on the phone; push approval |
| 04 — Tours + Capture | Gate met except observation hotspots (2026-11-27) | T01–T07 done: **real T Blok photo walkthrough published** (10 stops, tour `01a21e4c-…94ab`), tour API + uploads (backend 216/216), iOS viewer + text tour (23/23 unit, UI 6/6); T08 skipped (no 360° camera); T09 → Phase 02 (ADR-021); T10/T11 UI not started (P1) | Hotspots need **published observations at T Blok** (Phase 02 Lens on site); manual VoiceOver run on a phone; Phase 03 place-detail slot for tours |
