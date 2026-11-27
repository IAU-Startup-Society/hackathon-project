# 07 — Demo script and runbook

## 1. Backend

```sh
cd accesslens-backend
pnpm db:up                     # PostgreSQL/PostGIS on 127.0.0.1:5433 (Docker)
pnpm build && pnpm start       # port from .env (3310 = shared device server; ask before restarting it)
ngrok http 127.0.0.1:3310 --inspect=false   # HTTPS for the phone (see docs/accesslens/STATUS §8)
# 2026-11-28: :3310 was rebuilt and restarted with /v1/live/frames; the running ngrok was left as is (shared).
```

Environment variable **names** (values in `.env`, never committed): `AI_PROVIDER` (`gemini`|`fixture`), `GEMINI_API_KEY`, `GEMINI_MODEL` (`gemini-3.5-flash-lite`), `AI_DAILY_BUDGET_USD`, `LIVE_ANALYSES_PER_MINUTE` (24), `LIVE_ANALYSES_PER_DAY` (1500), `DATABASE_URL`, `JWT_ACCESS_SECRET`.

## 2. iOS app

```sh
cd accesslens-app
scripts/fetch-live-models.sh   # downloads + SHA-256-verifies DETR F16P8 into AccessLens/LiveModels (gitignored)
xcodegen generate              # only if project.yml changed
open AccessLens.xcodeproj      # scheme "AccessLens Demo" for the iPhone (Config/Demo.local.xcconfig = tunnel URL)
```

Without the model the app still builds; Lens then shows "Live detection not installed" (and "LIMITED · cloud only" if live cloud is on).

Tests: `cd AccessLensKit && xcodebuild -scheme AccessLensKit-Package -destination 'platform=iOS Simulator,name=iPhone 17e' -derivedDataPath ../DerivedData/live2pkg -skipPackagePluginValidation test` (SpatialKit tests run only through the package scheme). Photo-mode mask check on the Simulator: see 05 §1 (`LiveLensUITests`, needs `TEST_RUNNER_LIVE_DEMO_PHOTOS`).

## 3. Demo script (≈ 3 min, iPhone 13, real chair, permitted location, no people in view)

1. **Open Lens.** Safety card → consent. Scanning starts by itself: chip **LIVE · on-device only**. No Analyze press.
2. **Chair in the path** (1–2 m ahead, centre). Its silhouette turns **red** with "Chair · in the estimated path · about 1.5 m" once the floor is detected; before that, **amber** "possibly in the way" (image only). Say: *red needs floor contact measured by AR and two consecutive detections.*
3. **Pan sideways slowly.** The mask stays on the chair (rotation-compensated, re-segmented ~10×/s target).
4. **Move the chair to the side.** It turns amber "at the edge of the estimated path", then neutral/hidden when aside. **Remove it**: a faint outline shows for one frame, then nothing (expiry 3 misses / 0.9 s).
5. **Bag/box and stairs.** Bag/box: amber or red by position. Stairs: with **Assess for → Manual wheelchair**, "level change ahead" becomes an obstruction; with **Cane**, it stays a potential barrier. *Same evidence, different needs.*
6. **Turn on live cloud** (card "Add cloud descriptions while scanning?" → Allow). Chip becomes **LIVE**; rows say "On-device + cloud"; extra items appear under "Also described by cloud analysis (not located)" (e.g. a cable).
7. **Airplane mode.** Chip **LIVE · cloud limited**: "No connection: on-device detection continues".
8. **Capture for review** (shutter): the existing reviewed flow → findings tray → Save to place. Live detections themselves are never published.

Claims to avoid: "safe", "accessible", "obstacle-free", any accuracy %, any FPS not measured on the phone.

## 4. Physical-device checklist (iPhone 13) — run in this order

Setup: `accesslens-app/scripts/live-eval/device-run.sh` (recorder on). In Lens: ⋯ → *Show measurements*. Screen-record (Control Centre) for alignment. Note the wall-clock time at the start of each step so the metrics file can be matched to it. Permitted location, no people in view.

| # | Scenario | What to look at | Pass if |
|---|---|---|---|
| 0 | Safari → tunnel `/v1/health` | backend reachable from the phone | `{"status":"ok"}` |
| 1 | Benchmark (⋯ → Benchmark), once at nominal thermal | median/p90 per compute unit | record; choose the fastest |
| 2 | Chair in the middle of the walkway, 1.5 m | red after floor found; label distance | red within ~1 s, mask on the chair outline |
| 3 | Same chair moved to the side / 1.5 m off-centre | amber "at the edge" → hidden | no red |
| 4 | Pan left/right slowly, then fast | mask stays on the chair | ≤ 30 px offset slow (03 §2), no flicker |
| 5 | Remove the chair | fade-out outline, then nothing | gone ≤ 1 s |
| 6 | Table, backpack/handbag, suitcase, cardboard box | outlines + names | each detected or documented as missed |
| 7 | Cable on the floor, threshold, curb | **expected: not outlined on device**; with live cloud on, listed as "not located" | no false "clear" claim |
| 8 | Stairs (down and up) with *Assess for* = Manual wheelchair, Walker, Cane | wheelchair/walker red "level change", cane amber | matches 04 rules |
| 9 | Narrow passage / doorway | door within ~1.5 m: amber "door ahead" | no width claim |
| 10 | 3+ obstacles at once | ≤ 4 labels, no overlap; summary ranks red first | readable |
| 11 | Object entering/leaving the frame; a person walking past (consenting team member) | new track, expiry, people amber only | no stale mask |
| 12 | Unknown object (e.g. a bucket, folded stand) in the path | "Object" amber; red only with cloud corroboration | as designed |
| 13 | Dim light, bright window light | statuses, detection changes | record misses |
| 14 | Cloud: Allow live cloud → LIVE; airplane mode → "cloud limited"; back online | local scanning continues throughout | no freeze |
| 15 | 10 minutes continuous scanning | thermal, battery, memory in the file | no `critical`; memory stable |
| 16 | Background → foreground, pause/resume, permission denied (Settings) | stops/restarts; photo-mode banner | correct statuses |

Afterwards: `scripts/live-eval/pull-metrics.sh`, then fill 05 §4 and STATUS §3–4 with the measured values (and only those).
