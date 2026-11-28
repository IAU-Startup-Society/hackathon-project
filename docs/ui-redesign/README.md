# AccessLens consumer UI/UX redesign (2026-11)

> **Brief:** "AccessLens — Complete Consumer UI/UX Redesign" master prompt, supplied by the founder in the session on 2026-11-28 (not stored in the repository) — "Apple × ikas × Reachype": native, minimal, premium, human, accessible.
> **Status:** see [STATUS.md](STATUS.md). **Owner:** session `hackathon-fe` (Claude Code), working in parallel with the Path-First (`hackathon-11`) and Indoor/Panorama (`hackathon-19`) sessions under [PARALLEL-WORK.md](../accesslens/PARALLEL-WORK.md).

This folder documents the redesign of the consumer-facing iOS app. It does **not** replace the product, design or engineering docs; it links to them:

- Product and original design system: [../accesslens/02-product-requirements.md](../accesslens/02-product-requirements.md), [../accesslens/04-ux-and-design-system.md](../accesslens/04-ux-and-design-system.md)
- Live 2.0 (on-device segmentation, live cloud): [../live-2/README.md](../live-2/README.md)
- Path First (Lens HUD, AccessPath): `docs/path-first/` (owned by `hackathon-11`)

| File | Contents |
|---|---|
| [STATUS.md](STATUS.md) | What is proposed / implemented / simulator-verified / device-verified, per screen |
| [01-ux-audit-and-screen-inventory.md](01-ux-audit-and-screen-inventory.md) | Baseline evidence, screen inventory, journeys, design debt vs missing functionality |
| [02-reference-research-and-design-direction.md](02-reference-research-and-design-direction.md) | Sources (with access dates and limits), what we take from Apple, ikas and Reachype |
| [03-design-system.md](03-design-system.md) | Tokens (with measured contrast), typography, spacing, radii, components |
| [04-information-architecture-and-user-journeys.md](04-information-architecture-and-user-journeys.md) | Tabs, navigation rules, progressive disclosure, journeys before/after |
| [05-screen-specifications.md](05-screen-specifications.md) | Per-screen spec: purpose, hierarchy, states, identifiers kept |
| [06-localization-and-accessibility.md](06-localization-and-accessibility.md) | EN/TR copy rules, new strings, VoiceOver, Dynamic Type, contrast |
| [07-roadmap.md](07-roadmap.md) | Phases, sequencing with the other sessions, remaining work |
| [08-validation-and-screenshot-review.md](08-validation-and-screenshot-review.md) | How screenshots are captured, what was reviewed, defects found and fixed |
| [09-release-readiness-and-known-limitations.md](09-release-readiness-and-known-limitations.md) | What is not verified, risks, runbook |
| [phases/](phases/) | Phase 00–05 records |

## Rules this redesign follows

1. **Path first, obstacles second. Evidence before confidence.** No styling or copy turns an unknown into a "yes", a candidate passage into a route, or a link between photos into an accessible path.
2. **Lime is a brand and selection colour, never a verdict.** Status uses the semantic status tokens with glyph + words.
3. **One primary action per context**, progressive disclosure for evidence, and no card inside a card.
4. **Real data only.** No invented photos, reviews, scores, routes or measurements; fixtures stay labelled "Demo fixture".
5. **Shared-checkout etiquette.** Only files this session owns are edited; shared files get additive edits; commits are by pathspec.
