# 02 — Reference research and design direction

## 1. Reference register (accessed 2026-11-28)

| # | Source | Accessed how | What we could actually read | Used for |
|---|---|---|---|---|
| R1 | Reachype product screens, `~/Downloads/reachype-leads-profil/01-musteri-bul.png` (2880×3368) and `03-ino-detay.png` | Local file, founder's machine (not copied into the repo) | Full UI: canvas, panels, chips, check circles, segmented control, typography | **Primary visual reference.** Colours sampled with PIL at known points (§2) |
| R2 | Reachype admin web app, `~/dev/valiant/web/apps/reachype-admin` (`src/index.css` → `@keel/admin-ui`) | Local repo, read-only | A generic dark admin theme (`#0f1117`, `#667089`, …) | **Not used** — it is a shared admin UI kit, not the Reachype brand surfaces in R1 |
| R3 | `~/Downloads/reachype-leads-profil/reachype-dna.json` | Local file | Company/ICP facts only; no visual tokens | Not used |
| R4 | Apple Human Interface Guidelines — Maps, Accessibility (`developer.apple.com/design/human-interface-guidelines/…`) | WebFetch | **Nothing:** the pages render client-side and returned only their titles | Not cited. Guidance applied from the team's existing, previously sourced research ([../accesslens/18-source-register.md](../accesslens/18-source-register.md), [04 §8](../accesslens/04-ux-and-design-system.md)) and platform behaviour verified in the simulator (MapKit scoped controls, SwiftUI Dynamic Type, accessibility audit) |
| R5 | ikas.com home page | WebFetch | Copy and structure only (no CSS): short benefit-led headlines, paired primary/secondary calls to action ("Start Free Trial" / "Schedule a Call"), reassurance lines, FAQ | Tone and CTA pairing (§3) |
| R6 | Founder's baseline screenshots (57) | Local files | Current app as shipped | Audit ([01](01-ux-audit-and-screen-inventory.md)) |

No claims in these docs rest on R4's or R5's visual details; we could not inspect them.

## 2. What the Reachype reference shows (measured)

Sampled from R1 (scale-corrected pixel reads):

| Element | Value | Becomes |
|---|---|---|
| Page canvas | `#FCFCFA` | `canvas` |
| Panels / cards | `#FFFFFF` with a hairline | `surface` + `separator` |
| Sidebar, segmented track, quiet panels | `#F5F6F2` / `#F2F4EF` | `subtle` |
| Headings, check circles, primary text | `#171916` | `ink`, and the light-mode primary button fill |
| Selected chip ("Türkiye"), summary-card top stripe | `#C7F36B` | `accent` — selection and brand moments only |

Patterns observed: large tight headings with a muted one-line explainer; step indicator "Adım 1/4" as short bars; white panels on off-white with 16–20 pt radii and no heavy shadows; a single lime stripe to mark the summary card; charcoal check circles for completed/selected; pill-shaped segmented control on a subtle track; generous internal padding.

## 3. Direction: what each reference contributes

| Reference | We take | We do not take |
|---|---|---|
| **Apple (native)** | System font and text styles (Dynamic Type everywhere), native navigation stacks, MapKit with scoped controls, system menus/pickers/forms where they beat custom UI, the iOS 26 tab bar as is, Reduce Motion handling, VoiceOver traits | Glass on top of camera/map content where it breaks contrast; copying Apple Maps' chrome |
| **ikas (approachable product)** | Plain benefit-led copy ("Where are you going?", "Explore inside", "Review your needs"); one primary + one secondary action, paired; reassurance lines next to sensitive steps ("Stored only on this phone") | Marketing-page layout |
| **Reachype (identity)** | The palette in §2, hairline panels, step bars, charcoal primary actions, lime only for selection and a single accent per screen, generous spacing | The desktop dashboard layout (sidebar, multi-column) |

## 4. Design decisions

| ID | Decision | Why |
|---|---|---|
| D1 | Primary action = charcoal (`ink`) fill with white text in light mode; lime fill with charcoal text in dark mode | Reachype's charcoal CTAs; lime-on-light fails as a fill for white text and would read as "verified" |
| D2 | Lime never marks data quality. The "Demo fixture" label becomes a neutral dashed tag with a flask glyph | Brief §3.2: "Do not use brand lime as a shortcut for a verified-safe accessibility claim" |
| D3 | Status colours are semantic tokens with glyph + words; a status-coloured **stripe** marks the personal result card | Keeps the stripe idea from Reachype, but carries meaning only alongside glyph and text |
| D4 | Hairline (decorative) separators on cards; ≥ 3:1 `border` only on controls | WCAG 1.4.11 applies to controls, not containers; lighter, calmer pages |
| D5 | No hero photo on the place page; an accent category tile instead | The data model has no place photos — no invented imagery |
| D6 | Pin card instead of a modal preview sheet | Keeps the map interactive and the tab bar reachable; one fewer modal layer |
| D7 | Two-step guided profile creation; the full editor becomes the advanced path | The long form was the first thing new users met |
| D8 | Turkish copy stays in the polite *siz* form already used everywhere | Consistency across ~800 existing strings |
| D9 | Native `Form`s kept for capture data entry | System controls are superior for unit-aware entry and validation |
