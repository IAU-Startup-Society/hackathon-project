# AccessLens 3.0 — Path first

> **Path first. Obstacles second. Evidence before confidence.**

The live Lens no longer paints objects. It shows **one thin dashed line on the floor** along the passage the camera has actually observed, a stop bar where that observation ends (and why), at most one relevant object, and possibly helpful features such as ramp candidates — always as an *observed candidate, not a verified route*. Mapped indoor routes (AccessPath) are a separate product built by the indoor-platform session ([docs/indoor-platform/](../indoor-platform/)).

**Start here:** [STATUS.md](STATUS.md) (single progress reference).

| Doc | Contents |
|---|---|
| [01-audit.md](01-audit.md) | Screenshot review, ranked root causes with evidence, diagnostics added |
| [02-research-and-decisions.md](02-research-and-decisions.md) | Verified sources (model, depth, ARKit, Gemini, TR references, datasets) and decisions PF-01…PF-10 |
| [03-product-and-ux.md](03-product-and-ux.md) | Modes, Lens hierarchy, card states, alerts |
| [04-perception-and-spatial-architecture.md](04-perception-and-spatial-architecture.md) | Pipeline, coordinate spaces, components, honesty guards |
| [05-mobility-and-routing.md](05-mobility-and-routing.md) | Profiles, local passage planner, relevance; AccessPath boundary |
| [06-data-api-and-privacy.md](06-data-api-and-privacy.md) | API changes (prompt v2 only), what leaves the phone |
| [07-roadmap.md](07-roadmap.md) | Phases and the next three priorities |
| [08-test-and-performance-report.md](08-test-and-performance-report.md) | Tests, replay, evaluation, Gemini comparison, what is not measured |
| [09-demo-and-runbook.md](09-demo-and-runbook.md) | Commands, device checklist, demo script |
| [10-known-limitations-and-next-steps.md](10-known-limitations-and-next-steps.md) | Limitations, risks, next steps |
| [phases/](phases/) | Phase 00–07 specs |

Predecessor: [docs/live-2/](../live-2/) (Live 2.0 — continuous on-device segmentation). Its pipeline, consent, cloud endpoint and metrics recorder are reused unchanged.
