# AccessLens Live 2.0 — spatial Lens

Upgrade of the existing Lens (not a new app): continuous on-device segmentation with object-shaped overlays, path relevance personalised with AccessDNA, and Gemini as a low-frequency, stateless semantic layer. Read **[STATUS.md](STATUS.md)** first.

| Doc | Contents |
|---|---|
| [00 Audit](00-current-system-audit.md) | How a frame travelled; why the chair was missed (evidence) |
| [01 Research & model](01-research-and-model-selection.md) | Candidates, measurements, licences, choice |
| [02 Architecture](02-architecture.md) | Pipeline, coordinate spaces, files |
| [03 Roadmap](03-roadmap.md) | P0/P1/P2, device thresholds |
| [04 Contracts](04-model-and-api-contracts.md) | `POST /v1/live/frames`, prompt, model descriptor |
| [05 Tests & performance](05-test-and-performance-report.md) | What ran, numbers, device checklist |
| [06 Limitations & risks](06-known-limitations-and-risk-register.md) | What not to claim |
| [07 Demo & runbook](07-demo-and-runbook.md) | Setup, env var names, demo script |
| [DECISIONS](DECISIONS.md) | D-L2-01 … 20 |
| [eval/](eval/) | Labelled evaluation set (annotations only) |
| [phases/](phases/) | 01 detection+autoscan · 02 segmentation+tracking · 03 rendering · 04 traversability · 05 cloud fusion · 06 LiDAR (deferred) · 07 product integration · 08 validation |

Related main docs: [../accesslens/09-spatial-experience.md](../accesslens/09-spatial-experience.md), [../accesslens/08-accessibility-engine.md](../accesslens/08-accessibility-engine.md), [../accesslens/10-security-privacy-and-trust.md](../accesslens/10-security-privacy-and-trust.md).
