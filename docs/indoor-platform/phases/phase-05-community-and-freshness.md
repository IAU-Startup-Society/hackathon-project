# Phase 05 — Community and freshness (P1)

**State:** API DONE; iOS see STATUS

| | |
|---|---|
| Dependencies | Phase 01 |
| Implementation files | `src/indoor/*`, `RouteFeature/Reports*` |
| Migrations | 0008 (`barrier_reports`) |
| Test command | cd accesslens-backend && TEST_DATABASE_URL=postgres://accesslens:…@127.0.0.1:5433/accesslens_test_indoor pnpm test |

## Tasks

- P0 (of this phase): reports with one target, duplicates merged, contributor review, stale ≠ resolved, notes private, test reports labelled; route uses reports; `revision` polling.
- P1: SSE/WebSocket push (polling is enough at pilot scale); moderation queue.
- P2: report photos with redaction.

## Acceptance criteria and evidence

- A report from one client becomes visible on another ✅ (integration: `other` reports, `viewer` sees it).
- A confirmed closure changes the route or yields no compatible route ✅ (integration: confirmed elevator outage → `no_compatible_route`; resolved → verified again).
- Historic capture timestamps preserved ✅ (reports never touch tours or observations).

## Observed results

9/9 integration.

## Risks

Spam: global rate limit only.

## Fallback

Reports panel hidden if the endpoint fails; routes still computed.
