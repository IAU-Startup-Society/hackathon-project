# Phase 01 — Foundations

| | |
|---|---|
| Scope | Tokens, typography helpers, spacing/radii, components, state views, fixture label |
| Source files | `DesignSystem/ColorTokens.swift`, `Layout.swift`, `Components.swift` (new), `CategorySymbol.swift` (new), `StateViews.swift`; `Tests/DesignSystemTests/DesignSystemTests.swift` |
| Status | **Done — simulator-verified** |

## Tasks

1. New palette with the brief's values where they pass contrast, two adjusted (unknown, barrier) — [03 §1](../03-design-system.md#1-colour-tokens).
2. New tokens `subtle`, `separator`; Increase Contrast variants; `Color(RGBHex)` for fixed camera colours.
3. Radii `card 20 / control 14 / tile 12`, `Spacing.page`, `HitArea.primary 54`, `Font.alPageTitle/alSectionTitle`.
4. `alCard` → hairline surface; `alSurface`, `alFloating`.
5. Components: `ALButtonStyle` (+ `.alPrimary/.alSecondary/.alQuiet`), `ALIconButtonStyle`, `SectionHeader`, `IconTile`, `Tag`, `SelectionRow`, `StepProgress`, `Hairline`, `InlineNotice`, camera scrim colours.
6. Empty/error states with icon disc + primary Retry; `FixtureLabel` neutral dashed tag (same VoiceOver label).
7. Tests: contrast for every text token × {canvas, surface, subtle} × {light, dark, HC light, HC dark}; control borders; primary button; white pin glyphs; ink on lime.

## Compatibility

All existing public names kept (`Color.al.*`, `ColorToken` cases, `Spacing.*`, `Radius.card`, `HitArea.minimum`, `alCard()`, `StatusBadge`, `FixtureLabel`, `EmptyStateView`, `ErrorStateView`, `InfoRow`), so the other sessions' code compiles unchanged and picks up the new look.

## Results

See [08](../08-validation-and-screenshot-review.md) for test commands and counts.
