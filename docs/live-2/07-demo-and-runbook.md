# 07 — Demo script and runbook

## 1. Backend

```sh
cd accesslens-backend
pnpm db:up                     # PostgreSQL/PostGIS on 127.0.0.1:5433 (Docker)
pnpm build && pnpm start       # port from .env (3310 = shared device server; ask before restarting it)
ngrok http 127.0.0.1:3310 --inspect=false   # HTTPS for the phone (see docs/accesslens/STATUS §8)
```

Environment variable **names** (values in `.env`, never committed): `AI_PROVIDER` (`gemini`|`fixture`), `GEMINI_API_KEY`, `GEMINI_MODEL` (`gemini-3.5-flash-lite`), `AI_DAILY_BUDGET_USD`, `LIVE_ANALYSES_PER_MINUTE` (24), `LIVE_ANALYSES_PER_DAY` (1500), `DATABASE_URL`, `JWT_ACCESS_SECRET`. The live route needs the restarted server (the 3310 process predates `/v1/live/frames`).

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
4. **Move the chair to the side.** It turns amber "at the edge of the estimated path", then neutral/hidden when aside. **Remove it**: the mask disappears within a few frames (expiry 3 misses / 0.9 s).
5. **Bag/box and stairs.** Bag/box: amber or red by position. Stairs: with **Assess for → Manual wheelchair**, "level change ahead" becomes an obstruction; with **Cane**, it stays a potential barrier. *Same evidence, different needs.*
6. **Turn on live cloud** (card "Add cloud descriptions while scanning?" → Allow). Chip becomes **LIVE**; rows say "On-device + cloud"; extra items appear under "Also described by cloud analysis (not located)" (e.g. a cable).
7. **Airplane mode.** Chip **LIVE · cloud limited**: "No connection: on-device detection continues".
8. **Capture for review** (shutter): the existing reviewed flow → findings tray → Save to place. Live detections themselves are never published.

Claims to avoid: "safe", "accessible", "obstacle-free", any accuracy %, any FPS not measured on the phone.

## 4. Real-device checklist

See 05 §4. Also: permission denied → photo mode banner; background/foreground → scanning stops and restarts; pause/resume; AR coaching/relocalising → "tracking limited"; VoiceOver reads the summary rows; Dynamic Type at AX sizes; Reduce Motion (no animations are used).
