# AccessLens Indoor Spatial Platform

> **Path first. Obstacles second. Evidence before confidence.** · **Scan once. Explore many times. Navigate with context.**
>
> This folder documents the indoor evolution of AccessLens: a shared, versioned indoor graph per venue (AccessGraph), deterministic profile-aware routing (AccessPath), an immersive viewer for our own authorised imagery (AccessView), temporary barrier reports (AccessCommunity) and a conservative, non-AR-first indoor navigation flow. Live status: [STATUS.md](STATUS.md).

## Why a new folder

`docs/accesslens/` holds the original 19-document plan (Phases 00–08) and `docs/live-2/` the live camera work. The master prompt asks for a dedicated, phase-by-phase indoor platform documentation set; it **extends** those documents rather than replacing them. Where a decision changes an earlier document, it is recorded in the owning document's ADR log as well as here.

## Reading order

| If you are… | Read |
|---|---|
| A judge or teammate | [03 Product & UX](03-product-and-ux.md) → [10 Demo & runbook](10-demo-and-runbook.md) → [11 Limitations](11-limitations-and-future-work.md) |
| An engineer joining | [STATUS](STATUS.md) → [01 Audit](01-audit.md) → [04 Data & API](04-spatial-data-and-api.md) → [06 Routing & localization](06-routing-and-localization.md) |
| Reviewing evidence | [02 Research & sources](02-research-and-source-register.md) → [09 Test & performance](09-test-and-performance-report.md) |

## Documents

| # | Document | Owns |
|---|---|---|
| — | [STATUS](STATUS.md) | What works, verified how, what is blocked |
| 01 | [Audit](01-audit.md) | What existed before this work, with evidence; gaps |
| 02 | [Research & source register](02-research-and-source-register.md) | 76 primary sources (IP-01…IP-76), decisions |
| 03 | [Product & UX](03-product-and-ux.md) | Modules, flows, wording rules |
| 04 | [Spatial data & API](04-spatial-data-and-api.md) | Coordinate frames, graph versions, contracts, migration 0008 |
| 05 | [Capture & viewer](05-capture-and-viewer.md) | AccessCapture workflow, AccessView 360°/directional viewer |
| 06 | [Routing & localization](06-routing-and-localization.md) | AccessPath rules, indoor positioning, AR gating |
| 07 | [Privacy & verification](07-privacy-and-verification.md) | Evidence levels, reports, redaction, retention |
| 08 | [Roadmap](08-roadmap.md) | Phase order and gates |
| 09 | [Test & performance report](09-test-and-performance-report.md) | Exact test runs and measurements, by verification level |
| 10 | [Demo & runbook](10-demo-and-runbook.md) | How to run backend + app, demo script, fallbacks |
| 11 | [Limitations & future work](11-limitations-and-future-work.md) | What is not done or not validated |

Phase specifications: [phases/](phases/) — [00](phases/phase-00-audit-research-architecture.md) · [01](phases/phase-01-capture-and-data-foundation.md) · [02](phases/phase-02-accessview-and-accessmap.md) · [03](phases/phase-03-accesspath-and-journey-preview.md) · [04](phases/phase-04-positioning-and-guidance.md) · [05](phases/phase-05-community-and-freshness.md) · [06](phases/phase-06-device-validation-and-pilot.md) · [07](phases/phase-07-advanced-spatial-platform.md)

## Rules that apply to every change

1. A tour link or a camera path is **never** traversability evidence. Only graph connections plus published, human-reviewed evidence are.
2. Unknown is never counted as passable. Routes with unverified conditions are shown separately from verified ones.
3. No invented geometry, distances, slopes, panoramas, live imagery or test results. Fixtures are labelled "Demo fixture"; test reports are labelled "Test report".
4. Routing, graph viewing and tour viewing never call an AI provider.
5. Profiles are request bodies only (ADR-014): not stored, not logged.
