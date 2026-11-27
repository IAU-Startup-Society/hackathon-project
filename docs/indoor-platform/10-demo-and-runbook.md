# 10 — Demo and runbook

## 1. Backend

```sh
cd accesslens-backend
pnpm db:up                 # Docker Postgres 18 + PostGIS on 127.0.0.1:5433 (never touch :5432)
pnpm db:migrate            # applies 0008_indoor_platform (additive)
pnpm build && pnpm start   # :3310 from .env — the server the phone reaches through ngrok
ngrok http 127.0.0.1:3310 --inspect=false
```

The shared :3310 process must be restarted (by the founder, PARALLEL-WORK §7) before the phone sees the indoor endpoints. Only restart when `pnpm typecheck && pnpm test` pass for the whole tree. For a side check without disturbing it: `PORT=3350 node --env-file-if-exists=.env --import @swc-node/register/esm-register src/main.ts`.

Contributor access: `pnpm invite:create --role contributor` → redeem in the app (Me tab) or `POST /v1/auth/invite/redeem`.

## 2. App

```sh
cd accesslens-app
xcodebuild -project AccessLens.xcodeproj -scheme AccessLens \
  -destination 'platform=iOS Simulator,name=<your simulator>' \
  -derivedDataPath DerivedData/<yours> -skipPackagePluginValidation test
```

Physical iPhone 13: scheme **AccessLens Demo** with `Config/Demo.local.xcconfig` pointing at the ngrok URL (accesslens-app/README). Do not update the phone to iOS 27 (Xcode 26.4 cannot deploy to it).

## 3. Surveying T Blok so routing has something true to say (founder, on site)

1. Walk the route entrance → classroom 19 with a tape measure. For each physical link you verify, record a connection (Capture → "From here you can reach…", or `POST /v1/places/{id}/connections`) with the correct `mode` (walkway, door, elevator, stairs). **Only links you physically checked.**
2. Ride the floor −1 elevator: does it stop at −2? If yes, add a checkpoint for the −2 elevator landing and an `elevator` connection. If no, record nothing — "not connected" is the correct answer.
3. Add tape-measured clear widths on doors/passages (`POST …/connections/{id}/evidence` with `measurement: {quantity: clear_width, unit: cm, method: tape_measure}`).
4. Publish: `POST /v1/places/{id}/graph/publish {"note": "survey <date>"}`.

## 4. Demo script (honest version)

1. **Map** → T Blok → place page shows personal status, photo walkthrough, route card with coverage ("8 checkpoints · 2 connections · schematic").
2. **Explore inside** → move through the 10 real photos; open the stairs and elevator hotspots (evidence + dates).
3. **Plan a route** with the manual-wheelchair profile, entrance → classroom 19 → "These points are not connected in the mapped data yet" (today) or, after the survey, the truthful result. Switch to a profile without needs on a stairs segment → verified stairs route. This contrast is the point: the same graph, different needs, no guessing.
4. **360° viewer** (fixture TEST PATTERN node, labelled Demo fixture) to show the renderer — never presented as T Blok imagery.
5. **Reports**: second phone/simulator files a *Test report* "elevator out of service" on the elevator connection; first device's route result shows "Conditions changed — re-check route"; contributor confirms → route becomes "No route matches your needs"; resolve → back.
6. **Navigation**: Start navigation → "I'm at …" steps; point out that AR arrows are intentionally absent without an aligned venue map.

Backup: screen recording of the simulator run (label "Simulator"), plus the API responses captured in 09.

## 5. Claims checklist (say / don't say)

Say: "verified conditions for your settings in the mapped data", "not connected in the mapped data yet", "test report", "prototype". Don't say: "safe route", "fully accessible", "live view", "360° tour of T Blok", "AR navigation works".
