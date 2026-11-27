# STATUS

> **Last updated:** 2026-11-27 · **Current phase:** 00 — Research and planning (**DONE**) · **Next:** Phase 01 — Foundation (**APPROVED, NOT_STARTED**)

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
| iPhone models and iOS versions; LiDAR available? | — |
| Xcode used; blank app runs on device? | — |
| AI provider key (paid tier) and budget cap set? | — |
| Hosting: deployed URL or tunnel | — |
| Capture permission (who, where, when) | — |
| 360° camera available? | — |
| Pitch format and language | — |

## 7. Next recommended action (after approval)

**P01-T01:** connect the iPhone 13, read its iOS version, and run a blank SwiftUI app on it from Xcode 26.4. If the phone is on iOS 27.x, update the Mac to macOS 26.6.x and install Xcode 27.2 side by side (or use another Mac) before any other work. Then follow [phase-01](phases/phase-01-foundation.md).
