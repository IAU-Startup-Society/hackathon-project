# 07 — Performance and security

## 1. Performance

No new measurements were possible (no device, no app build in this session). Measured/structural facts:

| Area | Fact | Source |
|---|---|---|
| Frame processing | one frame in flight, extra frames dropped; adaptive pacing | code; Live 2.0 stabilisation `f0cab0d` |
| Cloud frequency | one request in flight, server limits per minute and per day, daily USD budget | `test/unit/live.test.ts` |
| Route latency (server) | pure function over a ≤ dozens-node snapshot; full integration suite runs in seconds | tests; not profiled |
| Camera / thermal / memory on device | **unmeasured** — use the metrics recorder (`-ALLiveMetrics YES`, `scripts/live-eval/pull-metrics.sh`) during the 10-minute run D10 | path-first 09 |
| Panorama texture memory | 360° viewer exists; only a fixture test pattern is loaded; no real 2:1 pano exists | indoor 05 |

No optimisation was made: none was supported by a measurement. No new model or depth pipeline was added.

## 2. Security and privacy (checked 2026-11-28)

| Check | Result |
|---|---|
| Secret files tracked by git (`.env`, `*.session.json`, `*.local.xcconfig`, certs) | none; `.env` and `Config/*.local.xcconfig` git-ignored |
| Gemini key value in git or in `var/device-server-3310.log` | 0 occurrences (exact-string scan) |
| `Authorization`/bearer tokens in the server log | 0 occurrences |
| Map publish permission | guest → **403** (live check); contributor-only in service + tests |
| Route profile | stateless, "not stored or logged" (controller comment; route body not in request logs) |
| Barrier reports | contributor confirmation required before they close a route; unconfirmed = unverified (tests) |
| Live frames | stateless, no rows written (path-first integration test); key only in a request header |
| Survey photos | eval frames stay in gitignored `var/`; survey doc forbids faces/screens |
| New script `graph:publish` | uses the same 0600 gitignored session file as `tour:load`; never prints tokens |

Not done: dependency audit (`pnpm audit` needs network access to the registry; run it before any public deployment), penetration test, production config review (there is no production deployment).
