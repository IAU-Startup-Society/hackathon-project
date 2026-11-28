# Phase 05 — Polish, accessibility and validation

| | |
|---|---|
| Scope | Screenshot review rounds, accessibility audits, TR/dark/AX passes, docs, release notes |
| Status | **Done on the Simulator; device validation not done** (see [09](../09-release-readiness-and-known-limitations.md)) |

## Done

- Four screenshot review rounds (r1–r4) on a dedicated simulator with real local API data; every defect found is listed with its fix in [08 §2](../08-validation-and-screenshot-review.md#2-review-rounds-and-what-each-found).
- Final pass in four variants: EN light, TR light, EN dark, EN Accessibility L — 19 screens each (`screenshots/sheet-*.jpg`); venue-photo frames reviewed locally only.
- Accessibility audits driven from the existing UI tests; fixes made in the UI (wrapping, stacking, opaque bars, system title, explicit header fonts, charcoal CTA) — audit policies untouched.
- Motion: one spring for the pin card (off with Reduce Motion), press feedback on buttons (off with Reduce Motion). No haptics added (no meaningful event in the redesigned screens warranted one; the Lens session owns Lens haptics).

## Exit check

| Criterion | State |
|---|---|
| Every reachable screen migrated or listed | Migrated: Explore, place page, tour entry/viewer, Me, profiles, capture (restyle), Lens chrome. Kept as is: text tour and hotspot card (tokens only), Lens HUD/overlay (Path-First session) |
| Builds pass | App builds; 195 unit tests pass |
| UI tests | 4 pass, 4 fail on contrast audits under top bars — founder decision ([STATUS](../STATUS.md)) |
| App Store-ready | **No claim** — simulator evidence only |
