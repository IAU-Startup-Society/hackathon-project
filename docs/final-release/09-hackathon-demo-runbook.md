# 09 — Hackathon demo runbook

> **Message:** *A person can understand a venue before visiting it, and better understand possible passages and relevant obstacles when they arrive.*
> **Honesty rules:** fixture data is always called "demo fixture"; Lens shows *candidate* passages, never routes; "not connected" means *the venue is not fully mapped yet*, not *inaccessible*. Detailed scene checklists: [indoor-platform/10](../indoor-platform/10-demo-and-runbook.md), [path-first/09](../path-first/09-demo-and-runbook.md).

## 1. Before the demo (T-60 min)

| # | Check | How | OK when |
|---|---|---|---|
| S1 | Backend on :3310 | `curl -s localhost:3310/v1/health` | `{"status":"ok"}` (restarted 2026-11-28 03:3x with indoor + live endpoints) |
| S2 | Indoor endpoints | `curl -s -o /dev/null -w "%{http_code}" localhost:3310/v1/places/53a2e98a-904e-8936-8ce6-27fb669542fa/graph` | `401` (exists, needs a token) — `404` means an old build is running |
| S3 | Tunnel | `pgrep -fl ngrok` → `ngrok http 127.0.0.1:3310`; on the **phone** in Safari open `https://publisher-facing-congrats.ngrok-free.dev/v1/health` | `{"status":"ok"}` on the phone (the Mac itself could not reach the tunnel URL on 2026-11-28 — test from the phone) |
| S4 | Postgres | Docker container on 127.0.0.1:5433 (`docker ps`) | running — never touch :5432 |
| S5 | Gemini key / budget | `.env` has `AI_PROVIDER=gemini`; budget vars set | Lens card shows "Live" with cloud; without it Lens still works on-device |
| S6 | App on iPhone 13 | scheme **AccessLens Demo**, `scripts/live-eval/device-run.sh` | app launches, Explore shows the map |
| S7 | Profiles | Me → profiles: one *Wheelchair* and one *no needs* (or *Cane*) profile | both selectable from the profile chip |
| S8 | Contributor | AccessCapture shows T Blok without asking for an invite | else `pnpm invite:create` and redeem in AccessCapture |
| S9 | Battery / thermal | phone > 80 %, case off, Low Power off, brightness high | — |
| S10 | Backup video | screen recording of the full flow on the simulator **labelled "Simulator"** and, if possible, on the phone | file on the laptop desktop |

Data you need: T Blok (real, 10-photo walkthrough, incomplete map), Demo fixture · Fixture Hall FX-01 (complete fixture graph, verified routes, 360° test pattern). **Open both through Explore search** — type "T Blok" or "Fixture" (checked on :3310). The fixture pin is ~17 km from T Blok (40.85, 28.85), so it is not on the map around the campus. Physical props for Lens: a chair, a clear corridor, ideally stairs with a ramp next to them.

## 2. Short demo (5 min)

| Scene | Do | Say |
|---|---|---|
| 1 Discover | Explore → map → **T Blok** → place page | "Real venue our team captured. You see what is known, what is unknown, and how fresh it is — no invented score." |
| 2 Explore | *Photo walkthrough* → step through entrance → -1 elevator → -2 corridor → classroom 19 | "Scan once, explore many times. These are ordinary photos linked as viewpoints, not a 360° tour." |
| 3 Personalize | Switch profile chip Wheelchair ↔ no needs on the place page | "Same building, different person, different answer." |
| 4 Plan | **Demo fixture · Fixture Hall** → *Plan a route* → E1 Main entrance → R101 Seminar room. Wheelchair: 6-step verified route. No needs: shorter 4-step verified route (both measured on :3310 on 2026-11-28; check on stage which connections each uses) | "Labelled demo fixture. A shorter route with stairs is never offered to a wheelchair user; missing data is never treated as accessible." Then T Blok entrance → classroom 19: **"not connected in the mapped data yet"** — "honest answer: our survey of this building isn't finished." |
| 5 Understand | Lens tab → point down a corridor; put the chair in the way | "Path first: one line on the floor where the floor is actually seen; it stops before the chair. Candidate passage, not a navigation instruction." |
| 6 Contribute | AccessCapture → T Blok → checkpoint → observation → review | "Every contribution is reviewed before anyone else sees it." |
| 7 Adapt | Fixture route → file *Test report* "elevator out of service" from a second device/simulator → route changes; resolve → back | "Temporary barriers change routes for everyone, after confirmation. This is a test report." |

## 3. Long demo (12 min)

Short demo, plus: place detail evidence and dates per fact; hotspots on stairs/elevator photos; journey preview pages and manual "I'm at…" navigation (no AR arrows — no aligned venue map); Lens profile switch Wheelchair → Cane wording change; Lens in airplane mode ("on-device only"); stale-report rule ("an expired report is unknown, not resolved"); the 360° viewer on the fixture TEST PATTERN node to show the renderer (labelled, never presented as T Blok).

## 4. Recovery

| Symptom | Fix |
|---|---|
| App shows network errors everywhere | Phone Safari → tunnel `/v1/health`. If down: restart `ngrok http 127.0.0.1:3310 --inspect=false`; the free URL may change → `Config/Demo.local.xcconfig` + rebuild. Otherwise switch to the backup video. |
| Route section missing / 404 | Old server build: in `accesslens-backend/` stop the `node … dist/main.js` on 3310, `pnpm build && pnpm start` |
| Lens black or frozen | Leave Lens and reopen (camera is released on exit); Settings → camera permission; restart app |
| Lens no cloud hints | Fine — say "on-device only"; check `.env` key/budget later. Never retry in a loop on stage |
| Phone hot / slow | Pause Lens (top bar), lower brightness, continue with map/route scenes |
| Elevator report doesn't change the route | Report must be *confirmed* by a contributor; unconfirmed = "unverified", by design |

## 5. Fallbacks

- **No internet:** Lens on-device works (airplane mode = a feature to show). Map/tour/route need the backend: run the app in the **simulator on the Mac against `localhost:3310`** (Debug scheme) — no tunnel needed — or play the backup video.
- **T Blok map still incomplete:** show the T Blok "not connected" result as an honest state, and do routing on the labelled fixture. If the survey (05) is done and published, show the real T Blok route instead — and say which measurements back it.
- **Phone unavailable:** simulator for everything except Lens; Lens from the backup recording (labelled).

## 6. Say / don't say

Say: "candidate passage", "not connected in the mapped data yet", "verified for your settings in the mapped data", "demo fixture", "test report", "prototype".
Don't say: "safe route", "fully accessible", "it detects ramps", "360° tour of T Blok", "AR navigation", "verified" about anything Lens shows.
