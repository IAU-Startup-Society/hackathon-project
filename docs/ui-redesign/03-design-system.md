# 03 — Design system

Single source of truth: `accesslens-app/AccessLensKit/Sources/DesignSystem/` (`ColorTokens.swift`, `Layout.swift`, `Components.swift`, `StateViews.swift`, `StatusBadge.swift`, `CategorySymbol.swift`). Every existing public name was kept so other sessions' code keeps compiling; values and styling changed.

## 1. Colour tokens

| Token | Light | Dark | High contrast (L / D) | Role |
|---|---|---|---|---|
| `canvas` | `#FCFCFA` | `#111311` | — | Page background |
| `surface` | `#FFFFFF` | `#1C1E1B` | — | Cards, floating controls |
| `subtle` *(new)* | `#F2F4EF` | `#262924` | — | Secondary buttons, tiles, tracks |
| `separator` *(new)* | `#E4E6DF` | `#2E312C` | `#B9BCB3` / `#51554D` | Decorative hairlines |
| `ink` | `#171916` | `#F2F3EE` | — | Text, light-mode primary fill |
| `inkSecondary` | `#656962` | `#A6AAA2` | `#41443F` / `#CFD2CA` | Secondary text |
| `brand` | `#171916` | `#C7F36B` | — | Primary action fill / tint |
| `onBrand` | `#FFFFFF` | `#171916` | — | Text on `brand` |
| `accent` | `#C7F36B` | `#C7F36B` | — | Signature lime: selection, brand tile, Lens passage line |
| `border` | `#878B83` | `#757A71` | `#5A5E57` / `#9EA398` | Control boundaries (≥ 3:1) |
| `statusMeets` (verified) | `#16803D` | `#5BD08A` | `#0F5E2C` / `#8FE6B0` | Meets must-haves |
| `statusGaps` (uncertain) | `#B45309` | `#F2B54B` | `#8A3F05` / `#FFCF7A` | Gaps, needs a value |
| `statusBarrier` | `#C81E1E` | `#FF8A80` | `#9B1515` / `#FFB1AA` | Barrier for a must-have |
| `statusCannotConfirm`, `statusNoData` (unknown) | `#6B6F67` | `#A6AAA2` | `#4A4D46` / `#CFD2CA` | Unknown ≠ failure |
| `statusConflicting` | `#5E3A9E` | `#C9B3F5` | — | Reports disagree |

High-contrast values apply automatically when **Increase Contrast** is on (`UITraitCollection.accessibilityContrast`).

### Measured contrast (WCAG 2.x, computed in `DesignSystemTests` and by script)

| Pair | Ratio |
|---|---|
| ink on canvas / surface / subtle | 17.22 / 17.69 / 15.97 |
| inkSecondary on canvas / subtle | 5.70 / 5.06 |
| statusMeets on canvas / subtle | 4.88 / 4.53 |
| statusGaps on canvas / subtle | 4.89 / 4.53 |
| statusBarrier `#C81E1E` on subtle | 5.18 |
| unknown `#6B6F67` on canvas / subtle | 4.99 / 4.63 |
| border on canvas / subtle | 3.38 / 3.13 |
| ink on lime | 13.87 |
| white on ink (primary button) | 17.69 |
| white pin glyph on verified / uncertain / barrier / unknown | 5.02 / 5.02 / 5.74 / 5.13 |
| every high-contrast text token, worst case | ≥ 6.79 |

**Changed from the brief's proposal:** unknown `#73776F` → `#6B6F67` (4.45:1 on canvas failed); barrier `#DC2626` → `#C81E1E` (failed 4.5:1 on `subtle`); verified kept at `#16803D` (passes at 4.53:1 on `subtle`, the tightest case).

Camera/image overlays: `Color.al.cameraScrim` (black 72 %) behind white text; `Color.al.cameraPanel` (solid dark surface) when Reduce Transparency is on.

## 2. Typography

System font, text styles only (no fixed sizes), so Dynamic Type scales everything.

| Use | Style | ≈ size at default |
|---|---|---|
| Page title in content (`Font.alPageTitle`) | `.largeTitle.bold` | 34 pt |
| Section title (`Font.alSectionTitle`) | `.title3.bold` | 20 pt |
| Personal status line | `.title3.bold` | 20 pt |
| Card titles, row names | `.headline` / `.body.semibold` | 17 pt |
| Body | `.body` | 17 pt |
| Supporting | `.subheadline` | 15 pt |
| Provenance, captions | `.footnote` / `.caption` | 13 / 12 pt |

Weight hierarchy is restrained: one bold title per section, semibold for names, regular for everything else.

## 3. Spacing, radii, hit areas

- Spacing scale: 4 / 8 / 12 / 16 / 24 / 32 (`Spacing.xxs…xl`); page inset `Spacing.page` = 20.
- Radii (continuous corners): `Radius.card` 20 · `Radius.control` 14 · `Radius.tile` 12.
- Hit areas: `HitArea.minimum` 44 pt; `HitArea.primary` 54 pt (primary/secondary buttons; they grow with text).

## 4. Components (`Components.swift`)

| Component | Use | Notes |
|---|---|---|
| `ALButtonStyle(.primary / .secondary / .quiet / .destructive)`, `.alPrimary`, `.alSecondary`, `.alQuiet` | All actions | Press feedback scales 0.98 unless Reduce Motion; disabled primary turns `subtle` + `inkSecondary` |
| `ALIconButtonStyle(.light / .scrim)` | Floating round buttons on maps/images/camera | 44 pt |
| `SectionHeader(title, subtitle:, trailing:)` | Section headings | Header trait |
| `IconTile(systemImage:, tint:, fill:, size:)` | Category, template, mobility tiles | Decorative (hidden from VoiceOver); scales with Dynamic Type up to 1.8× |
| `Tag(text, systemImage:)` | Neutral facts ("Indoor tour") | Never a status colour |
| `SelectionRow` | Guided choices | Check glyph + 2 pt ink outline + `isSelected` trait |
| `StepProgress(current:, total:)` | "Step 1 of 2" bars | Decorative; caller writes the words |
| `InlineNotice(text, systemImage:, tone:, action:)` | Location off, errors, info | Tone colours the glyph only |
| `Hairline` | Row separators | `separator` token |
| `.alCard()`, `.alSurface()`, `.alFloating()` | Card, bare surface, floating control | No card inside a card |
| `EmptyStateView`, `ErrorStateView` | States | Icon disc, bold title, primary Retry |
| `FixtureLabel` | Mandatory "Demo fixture" tag | Neutral dashed tag + flask; VoiceOver "Demo fixture, not real data" |
| `StatusBadge` / `StatusStyle` | Personal status | Glyph + words + colour (unchanged API) |
| `CategorySymbol.name(for:)` | Category glyphs | Always paired with the category text |

## 5. Rules

1. One `.alPrimary` per screen context. Alternatives use `.alSecondary` or `.alQuiet`.
2. Lime (`accent`) only for: the brand/category tile, selected states (filter applied, active profile tile, selected template), and the Lens passage line. Never for verified/safe.
3. Status meaning = glyph + words + colour, never colour alone.
4. Surfaces do not nest. Other features' sections inserted into a page style themselves (the place page no longer wraps its `extraSections` slot in a card).
5. Over camera or photos, text sits on `cameraScrim` or a solid panel, not on glass.
