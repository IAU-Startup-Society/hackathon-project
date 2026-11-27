# Phase 00 — Audit, research and architecture

**State:** DONE (2026-11-28)

| | |
|---|---|
| Dependencies | — |
| Implementation files | docs/indoor-platform/* |
| Migrations | none |
| Test command | — |

## Tasks

- P0: audit code, data, contracts, rules (01); research with sources (02); architecture and minimum slice (03, 04, 06, 08).

## Acceptance criteria and evidence

- Evidence-based plan saved; existing behaviour understood; blockers listed. ✅ [01](../01-audit.md), [02](../02-research-and-source-register.md) (76 sources), [08](../08-roadmap.md).

## Observed results

Audit found routing, graph versions, reports, 360° rendering and navigation missing; T Blok graph has only 2 stairs connections. Research contradicted one assumption: SceneKit is soft-deprecated (WWDC25) → viewer uses RealityKit/other per 05.

## Risks

Research is desk research; nothing in 02 was tested by us.

## Fallback

—
