# 06 — Data, API and privacy

## 1. API changes

| Change | Where | Compatibility |
|---|---|---|
| Live prompt `live-2026.11-2` (new frozen file); `live-2026.11-1` kept for comparison | `accesslens-backend/src/analysis/prompts/live-2026.11-2.ts`, `src/live/live.service.ts` | Same request/response schema; `promptVersion` (a free string in the contract) now reports `live-2026.11-2` |
| `LIVE_PROMPT_VERSION` constant | `packages/contracts/src/live.ts` | Constant only; **`openapi.json` unchanged** (the value does not appear in it) |
| Comparison script | `src/scripts/live-v2-compare.ts` | Developer tool; real tokens; people-free frames only |

No new endpoint, table, migration or contract field was added by this work. Mapped routing APIs are the indoor-platform session's (`contracts/indoor.ts`, migration 0008).

## 2. What leaves the phone

| Data | When | Notes |
|---|---|---|
| Nothing from the path-first analysis | — | Ground grid, passage, relevance and profile constraints stay on the phone, in memory, for the AR session only |
| One live frame (upright JPEG ≤ 768 px, metadata stripped) + need codes + local detection boxes | Only with the separate live-cloud opt-in; ≤ 1 in flight, ≥ 3 s, scene-change gated, budget/rate limited | Unchanged from Live 2.0; not stored server-side (verified by `live-api.test.ts` row counts); logs carry counts/latency/cost only |
| Captured photo for review | Only on "Capture for review", with the existing consent and review/publish flow | Unchanged |

## 3. Ephemeral vs saved

- Live observations, the ground grid and the candidate passage are **ephemeral**: cleared on pause, stop, background, session reset or a floor-height change, and expire after 6 s (floor) / 10 s (blocking evidence).
- Nothing live becomes a place fact. Saving goes through Capture for review → review → publish (unchanged), with provenance.
- The details sheet says so: "Live observations are not saved."

## 4. Privacy notes

- The replay harness and evaluation outputs stay outside the repository (frames may contain people); only aggregate counts are in the docs.
- The Gemini comparison used the 6 people-free frames in `accesslens-backend/var/eval/live/frames` (gitignored) — the same set Live 2.0 used.
- No API key or secret is in code or docs; configuration is by environment variable names only (`GEMINI_API_KEY`, `GEMINI_MODEL`, `AI_DAILY_BUDGET_USD`, `LIVE_ANALYSES_PER_MINUTE`, `LIVE_ANALYSES_PER_DAY`).
- Known open item (Live 2.0): the ngrok local inspector keeps request bodies; restart ngrok with `--inspect=false` before demos.
