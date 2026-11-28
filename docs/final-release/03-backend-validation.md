# 03 — Backend validation

All runs 2026-11-28 in `accesslens-backend/` at HEAD `cca77cf` (backend tree clean), Node 24.22.2, pnpm 11.9.0.

## 1. Automated

| Command | Result |
|---|---|
| `pnpm typecheck` (contracts + engine build, `tsc --noEmit`) | ✅ exit 0 |
| `pnpm exec vitest run` (unit + integration + e2e HTTP, test DB) | ✅ **26 files, 264 tests passed**, 32 s |
| `cd packages/engine && pnpm exec vitest run` (routing + suitability engine) | ✅ **4 files, 56 tests passed** |
| `cd packages/contracts && pnpm exec vitest run` | ✅ **13 tests passed** |
| `pnpm build` | ✅ exit 0 (dist now includes `indoor/`) |
| Lint | no linter configured in the backend (not run) |
| Migrations | dev DB has all 9 (`0000`–`0008`); nothing pending; none applied by this session |

Expected warnings in the log: "gemini adapter is not implemented yet (Phase 02)" comes from the deliberate `UnavailableStub` in `src/analysis/fixture.provider.ts` used by tests, not from production code.

## 2. Coverage of the required scenarios (existing tests, read)

Routing (`packages/engine/test/route.test.ts`, `test/integration/indoor.test.ts`): verified step-free route vs shorter stairs route · stairs-only → no compatible route with stairs as blocker · disconnected → "not connected", never guessed · unknown widths → route with unknowns · unknown ramp slope → unknown · unknown-mode connection never verified · **a verified route is returned separately from a shorter route with unknowns** · confirmed elevator outage removes the route · unconfirmed outage = unverified, not closed · **stale report = unknown, not resolved** · one-way connections · unpublished/unreviewed evidence ignored · profile change changes the route · deterministic ordering and tie-breaks · only contributors publish · immutable snapshots, version list and restore · draft evidence private until publish.

Live API (`test/unit/live.test.ts`, `gemini.provider.test.ts`): prompt `live-2026.11-2` keeps v1 safety rules, ramps first-class and distinct from stairs/curbs, furniture cannot crowd out level changes · per-item validation (drop the item, never the frame) · observation cap with counted drops · rate limit per minute then per day with `Retry-After` · repair turn, 429 retry with jitter, no retry near deadline, abort not retried · key only in a header, not exposed on the instance · user turn carries only codes and numbers.

## 3. Live HTTP smoke test against the restarted :3310 (guest token)

| Request | Result |
|---|---|
| `GET /places/{T Blok}/graph` | 200 · v1 · 8 nodes · 2 edges · 4 isolated checkpoints · 3 floors · `isFixture:false` |
| `POST /places/{T Blok}/routes` entrance → Sınıf 19, manual wheelchair and custom | 200 · `not_connected` (both) — correct for the incomplete map |
| `GET /places/{fixture}/graph` | 200 · 9 nodes · 9 edges · 0 isolated |
| `POST /places/{fixture}/routes` E1 → R101 | wheelchair `verified_route` 6 steps; no needs `verified_route` 4 steps |
| `GET /places/not-a-uuid/graph` | 400 |
| `GET /places/{random uuid}/graph` | 404 |
| `GET /places/{T Blok}` | 200, `hasTour:true`, facts + sources + `factsAsOf` |
| `POST /places/{T Blok}/graph/publish` as guest | **403** |
| `GET /places/search?q=Fixture` / `q=T Blok` / `q=t blok` / `q=zzzznomatch` / `q=` | fixture · T Blok · T Blok (case-insensitive) · `[]` · 400 |
| `GET /places?bbox=<campus>` / `bbox=<empty sea area>` / inverted bbox | T Blok only · `[]` · 400 |
| `POST /live/frames` without token | 401 |

No paid Gemini request was made by this session. The smoke test created one guest session row (`clientLabel: final-release-smoke`), like any app launch.

## 4. Added

`pnpm graph:publish <placeId> [--note] [--restore N] [--yes]` (`src/scripts/publish-graph.ts`, commit `560ae6b`). Dry run (default) reads through the API as a guest; `--yes` publishes through the API under a contributor session. Verified: typecheck, dry run on T Blok and the fixture, invalid id → usage error. **The `--yes` path was not executed** (it would create a real map version; left for the founder after the survey).
