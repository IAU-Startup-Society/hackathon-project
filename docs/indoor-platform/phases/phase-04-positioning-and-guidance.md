# Phase 04 — Indoor positioning and live guidance (manual P0, AR P1)

**State:** Manual flow: see STATUS. AR: BLOCKED (no venue frame)

| | |
|---|---|
| Dependencies | Phase 03 |
| Implementation files | `RouteFeature/Navigation*` |
| Migrations | none |
| Test command | RouteFeatureTests |

## Tasks

- P0: manual start checkpoint, step list, "I'm at…", "I'm not sure where I am", pause/resume, report here; no AR.
- P1: QR/marker identifies checkpoint; marker-aligned AR ribbon only with a valid venue transform and normal tracking; stop drawing on tracking loss.
- P2: ARWorldMap relocalization.

## Acceptance criteria and evidence

- User completes preview/map flow without AR or LiDAR — manual flow (see STATUS).
- Loss of tracking removes misleading guidance — trivially met: no AR guidance is drawn without a venue transform.

## Observed results

See 09.

## Risks

Users may expect AR arrows; UI says why they are absent.

## Fallback

Floor list + text steps.
