# 04 — UX and Design System

> **Status:** proposed specification (planning, not implemented) · **Last updated:** 2026-11-27
> **Owns:** information architecture, user flows, screen specifications and states, status language, design tokens, the app's own accessibility requirements, copy and localization.
> **Related:** [02 Product requirements](02-product-requirements.md) · [08 Engine](08-accessibility-engine.md) (status semantics) · [09 Spatial experience](09-spatial-experience.md) (AR and tours) · [10 Security & trust](10-security-privacy-and-trust.md) (consent and safety copy).

---

## 1. Design principles

1. **Evidence first, verdicts second.** Every claim shows where it comes from, who confirmed it and when. A result never appears without its reasons.
2. **Calm and serious.** A consumer navigation product, not a dashboard or a tech demo: native components, generous spacing, few colours, no decorative AI effects (no sparkles, no glowing scan lines, no "magic").
3. **Native first.** SwiftUI system components (tab bar, navigation stacks, sheets with detents, lists, `Map`), SF Pro, SF Symbols. With the iOS 26 SDK, system components pick up the current system material automatically; we do not imitate it with custom blur. Using system components also means user settings such as Reduce Transparency and Increase Contrast are honoured.
4. **Every core answer works without AR and without a map.** Lists and text are first-class alternatives, not fallbacks.
5. **Respectful language.** Functional needs, not diagnoses; no pity, no heroics, no infantilising tone ([§10](#10-copy-and-tone)).
6. **Honest states.** Unknown, stale, conflicting, offline, demo-fixture and AI-suggestion states are always visible and distinct.

## 2. Information architecture

**Hackathon build: three tabs.** Explore · Lens · Me. Tours are opened from a place's detail page; Impact lives under Me. Five tabs would put thin screens on the main navigation and dilute the demo.

**After the hackathon (Phase 06):** add a Contribute tab (capture tasks, my drafts, reports) when there is enough contributor content to justify it.

```mermaid
flowchart TD
  App((AccessLens)) --> Explore[Explore<br/>map ⇄ list, search, filters]
  App --> Lens[Lens<br/>live AR · photo mode]
  App --> Me[Me<br/>needs profiles · impact · settings]
  Explore --> Place[Place detail]
  Place --> Personal[Personal result & reasons]
  Place --> Facts[Facts by checkpoint]
  Place --> Tour[AccessView tour]
  Place --> Reviews[Reviews]
  Place --> Report[Improvement report]
  Place --> Contribute[Add info → capture flow]
  Lens --> Findings[Findings tray & detail]
  Findings --> Save[Save to place → checkpoint → publish]
  Save --> Place
  Me --> Profiles[AccessDNA editor]
  Me --> Impact[My impact · community impact]
  Me --> Settings[Permissions · consent · data · language]
```

The middle tab uses a standard tab item (`camera.viewfinder`) rather than an oversized custom button: a custom centre button breaks native behaviour and is harder for VoiceOver and Switch Control users.

## 3. Key flows

### 3.1 First run (no forced disclosure)

```mermaid
flowchart LR
  W[Welcome] --> G{What brings you here?<br/>optional multi-select}
  G --> N{Set up your needs?}
  N -->|Choose a starting template| E[Edit must-haves & limits]
  N -->|Skip for now| X[Explore without a personal result]
  E --> L[Location primer → system prompt]
  X --> L
  L --> M[Explore map]
```

- Goals ("Plan visits for myself", "for someone else", "Contribute", "Just looking") only change which tips appear. They are stored on the device and never sent anywhere.
- The camera permission and the cloud-analysis consent are **not** asked during first run; they are asked the first time Lens opens ([§5.5](#55-lens-live-ar)).

### 3.2 Plan a visit (main end-user journey)

Explore → search or pan → pin with personal status → place detail → personal result ("Can't confirm: side-entrance ramp slope not measured") → facts by checkpoint with dates and evidence photos → "Explore inside" photo walkthrough → hotspot detail → back → optionally switch profile ("For: Dad") → result updates with reasons.

### 3.3 Capture on site (contributor journey and the demo's spine)

Lens → stand still and aim → **Analyze** → camera stays live while "Analyzing…" → markers appear on the stairs and door; findings tray lists suggestions → open a finding: evidence photo with its region, correct attributes, confirm → place an unplaced finding by tapping a surface (or "Place at centre") → **Save to place**: nearby place → checkpoint "Side entrance (east)" → "Is there a way in without steps here?" → optional measurement (tape, ±1 cm) → publish preview with attestations → **Published** → "View on map" opens the place detail, now showing the new evidence.

### 3.4 Report a barrier

Place detail or a published observation → "Create improvement report" → pick barrier observations → template draft (category, impact, conservative mitigations, optional responsible party) → edit → preview → share sheet (PDF / text).

## 4. Screen inventory and states

| Screen | Loading | Empty | Error | Permission denied | Offline | Stale data | Other |
|---|---|---|---|---|---|---|---|
| Explore map/list | Toolbar progress; existing pins stay | "No places with info here yet" + Contribute (contributors) | Banner with retry; keep last results | Location off → centred on the default campus area; banner "Location off — showing campus" + Settings link | Cached places with "Offline · updated 14:05" | Pin badge "may be outdated" when key facts are stale | Fixture places show a "Demo fixture" badge |
| Place detail | Skeleton rows | "No accessibility info yet — be the first to add some" | Retry; cached version if any | — | Cached detail with timestamp | Per-fact "Checked 26 months ago — may have changed" | `NO_MUST_HAVES_SET` → prompt to set must-haves |
| Lens | "Starting camera…" | — | Analysis failure toast with Retry / Add manually | Camera denied → explanation, Open Settings, "Use photo mode" | "Analysis needs internet" — capture and manual entry still work | — | Unsupported AR → photo mode; low tracking → coaching; fast motion → "Stop moving while scanning"; serious thermal state → pause analysis; budget reached → manual mode |
| Finding detail | Image loading placeholder | — | Save failed → retry, draft kept locally | — | Queue changes locally (P1) | — | AI suggestion label until confirmed |
| Save / capture flow | Nearby places spinner | No nearby places → search or create | Publish failed → keep drafts, retry | Location denied → search by name or pick on map | Save privately, publish later (P1) | — | Guest → "Saved privately. Publishing needs a contributor invite." |
| Tour viewer | Low-resolution image first, then full | No tour → card hidden | Image failed → retry; text tour still available | — | Cached tour if viewed before | Tour version date shown | Photo walkthrough label always visible |
| Profile editor | — | No profile → template picker | Invalid value inline (e.g. width 0) | — | Fully offline (on device) | Catalog updated → "New requirement available" | — |
| Report | Draft generating (local) | No barrier observations → explain what qualifies | Share failed → retry | — | Draft kept locally | Evidence older than 12 months flagged in the report | — |
| Impact | Skeleton | "No contributions yet" with how-to | Retry | — | Cached counts with date | — | Definitions on tap |

## 5. Screen specifications

### 5.1 Onboarding and consent

- Welcome: product name, tagline "See the world differently", one sentence of value, **Get started**.
- Needs set-up is optional and says "Stored only on this phone. Change it anytime." Template cards show the template name and the three most important must-haves it starts with. Choosing one opens the editor before saving.
- The location primer explains "To show places near you" and offers **Not now**. Approximate location is acceptable; Explore then works at neighbourhood scale.

### 5.2 Needs profile editor (AccessDNA)

- Grouped by **Getting in** (R01–R05, R13), **Moving inside** (R06, R09, R10, R12), **Facilities** (R07, R08, R11, R14).
- Each requirement row: label, a segmented control for importance (Must-have / Important / Nice to have / Not needed), and its parameter when relevant (stepper for steps, number field with "cm", slope field with "%" and an info button).
- The info button shows reference values with their jurisdiction and source ("US 2010 ADA Standards: max ramp running slope 1:12 (8.33 %)"), and the sentence "These are reference values, not a guarantee of what you can use."
- Width needs: "Your mobility aid's width plus room for your hands" with a short how-to-measure help.
- Multiple profiles: name + switch. The active profile appears as a chip on Explore and on place detail ("For: Me").
- VoiceOver: each row reads "Steps I can manage at the entrance. Must-have. Maximum 0 steps. Adjustable."

### 5.3 Explore (map and list)

- `Map` with the user location, our places as annotations, and a segmented **Map | List** switch in the toolbar. The list is sorted by distance and shows the same status, the main reason and the distance.
- Search field: our places first; contributors also see "Add a place from Apple Maps" results.
- Filter chips: category; "Meets my must-haves"; "Has a tour"; "Needs info" (helps contributors).
- Pins: a coloured shape **with a glyph** (see [§6](#6-status-language-colour-and-iconography)), white halo for contrast against map tiles, minimum 44 × 44 pt hit area. Selecting a pin raises a preview sheet (medium detent) with name, status, main reason, evidence count and update time.
- VoiceOver label for a pin: "Engineering Building B. Can't confirm your must-haves. 14 observations, updated today." The map announces that a list view exists.

### 5.4 Place detail

Top to bottom:

1. **Header:** name, category, distance, "Updated 2 h ago", and a "Demo fixture" badge where relevant.
2. **Personal result card:** status icon and label; the most important reason; the chosen entrance ("Use the side entrance (east)"); "Evidence answers 9 of your 11 needs"; profile chip to switch profiles; **See all reasons** expands the list grouped by Must-haves · Important · Nice to have, each with ✓ / ✗ / ? / ≠, checkpoint, tier and date, plus "Help fill this gap" actions on unknowns.
3. **Explore inside:** tour card with type label and number of stops.
4. **What's here (general facts):** grouped by checkpoint (Entrances, Inside, Elevators, Restrooms, Seating). Each fact shows its value, evidence tier ("Confirmed by 2 people"), date and an evidence thumbnail. This section is not personalised.
5. **AccessChain (P1):** a vertical timeline Entrance → Lobby → Elevator → Room → Restroom, each step with its personal state; unknown links are shown as dashed with "No information".
6. **Reviews:** structured summary ("Step-free entry: 3 yes · 1 partly") and recent reviews, labelled "Visitor experiences".
7. **Actions:** Add info · Confirm still accurate · Report a problem · Create improvement report · Share.
8. **Sources:** "AccessLens contributors (12) · Venue-declared (0)"; map attribution as required by the map provider.

### 5.5 Lens (live AR)

- **First open:** camera primer, then the system prompt. Then a **cloud-analysis consent** sheet: "When you tap Analyze, that one photo is sent to AccessLens and processed by an AI service to suggest features. Nothing is published unless you choose to. Faces should not appear; we [blur detected faces before upload — P1]." Choices: **Allow cloud analysis** / **Not now (manual mode)**. Changeable in Settings.
- **First-use safety card** (also in Settings → About): "AccessLens is an information tool, not a navigation or safety device. Stand still while scanning. A missing marker does not mean a path is clear."
- **Layout:** full-screen camera; top: tracking chip ("Move slowly to start" → "Ready") and place chip ("Near: Engineering B" / "Choose place"); bottom, within thumb reach: **Analyze** (64 pt), findings tray button with count, AR/Photo mode switch.
- **Analyze:** the keyframe thumbnail moves into the tray (cross-fade with Reduce Motion); a non-blocking "Analyzing… keep looking around" chip; the camera never freezes.
- **Results:** world-anchored markers (RealityKit) with SwiftUI labels projected next to them: icon + "Stairs · 4 visible steps · Suggestion". VoiceOver announcement: "3 suggestions: stairs, handrail, door. Open the findings list to review."
- **Personal relevance (toggle "Highlight what matters to me", on by default when a profile exists):** deterministic mapping from profile to feature: stairs with a step limit of 0 → "Possible barrier for you"; handrail when handrails matter → "Possibly useful"; ramp when ramp slope is a must-have → "Check slope". The wording stays tentative because one frame cannot see alternative routes.
- **Unplaced findings** show "Not placed" with **Place**: a centre crosshair with "Tap the stairs, or press Place at centre" — the button alternative works with VoiceOver and Switch Control.
- **Findings tray** (sheet, medium/large detents): the accessible, list-based interface for everything in AR — feature, attributes, limitations, state (suggestion / confirmed), and actions Confirm · Edit · Not this.

### 5.6 Finding detail

- The frozen evidence photo with the suggested region outlined (toggle), the feature type (changeable), attributes as native controls (stepper for visible steps with "more may be out of frame", segmented handrail left/right), limitations as plain text ("Partly out of frame").
- **Add measurement** (optional): quantity, value, unit, method (tape measure, laser, digital level, inclinometer app), ± uncertainty, and the note "Measurements with a tape or level are used for personal results; visual estimates are not."
- Buttons: **Confirm**, **Not this**, **Save**. The header label "AI suggestion — check before saving" disappears after confirmation.

### 5.7 Save to place (capture flow)

1. **Place:** nearby AccessLens places within 150 m (needs location), search, or **Create place** (contributor): name, category, pin on map (prefilled from GPS with its accuracy circle), optional Apple Maps place link.
2. **Checkpoint:** choose an existing one or create one (type, name, floor, main-route flag, primary entrance).
3. **Entrance question** (entrance checkpoints only): "Is there a way in without steps at this entrance?" Yes (level / ramp / lift) · No · Not sure.
4. **Review:** confirmed observations with their measurements.
5. **Connect (P1):** "From here you can reach…" another checkpoint, with mode (door, corridor, ramp, stairs, elevator) and direction.
6. **Publish preview:** exactly what becomes public (photos with redaction state), attestations: "I had permission to take these photos", "No identifiable people are visible", "This is not a private or sensitive space". **Publish** (contributor) or **Save privately** (guest, with "Have an invite code?").
7. **Done:** "Published to Engineering B — Side entrance" with **View on map**.

### 5.8 Tour viewer (AccessView)

- Full-screen node image. Top: "Stop 2 of 3 · Ground-floor corridor" and Close. A persistent type label: **Photo walkthrough** or **360° tour**.
- Hotspots: icon buttons with short labels (minimum 44 pt); tapping opens the observation card (feature, attributes, tier, date, evidence).
- Movement: labelled link buttons ("To the corridor →"), never bare arrows. Panoramas: drag to look, pinch to zoom, optional gyro (off by default), and **Look left / Look right** buttons for people who cannot drag.
- Transitions: short cross-fade; with Reduce Motion, an instant cut.
- **Text tour** toggle: the whole tour as an accessible list — each stop with its caption, its accessibility points and its exits. VoiceOver reads each stop's summary as a heading plus items.

### 5.9 Report creation

- Pick observations → category suggested from the observation (stairs without a step-free route → "Step-only entrance") → impact statement drafted from a template ("People who cannot use steps cannot enter through the main entrance. A step-free side entrance exists; its ramp slope has not been measured.") → mitigation checklist from the curated library → optional responsible party (free text) → preview → **Share** (PDF rendered on the device, or text).
- Fixed footer in every export: "Community observation recorded with AccessLens on 27 Nov 2026. Not an official inspection or compliance assessment. Structural changes should be assessed by a qualified accessibility professional."
- No ticket numbers, no "sent to the municipality", no cost estimates.

### 5.10 Impact

- **Mine:** observations published, places, confirmations by others, reports shared, barriers confirmed resolved.
- **Community (campus):** the same counts, deduplicated ([15 §5](15-business-and-impact.md#5-measuring-impact-honestly)).
- Every number has a "What counts?" definition. Never "people helped" or "lives changed".

### 5.11 Settings and permissions

Location (status + Settings link), camera, cloud analysis consent (toggle), "Highlight what matters to me", language (phone language / Türkçe / English), data: **Delete my unpublished scans now**, **Delete account** (Phase 06 with accounts), privacy notice, safety statement, licences and data attributions, app version.

## 6. Status language, colour and iconography

The status meanings are defined in [08 §7.4](08-accessibility-engine.md#74-overall-status-precedence). Each status has a label, a glyph and a colour; colour is never the only signal. Contrast ratios below were **computed** with the WCAG 2.x relative-luminance formula (script run 2026-11-27).

| Status | Glyph (proposed SF Symbol) | Light: text/icon on `#F7F9F5` | Dark: text/icon on `#141C18` | Pin (white glyph on fill) |
|---|---|---|---|---|
| Meets must-haves | `checkmark.circle.fill` | `#1B6B45` — 6.13:1 | `#7ED9A6` — 10.23:1 | `#1B6B45` — 6.49:1 |
| Meets · gaps | `checkmark.circle` + amber dot | `#8A5300` (dot/text) — 5.97:1 | `#F2B84B` — 9.70:1 | `#8A5300` — 6.33:1 |
| Can't confirm | `questionmark.circle.fill` | `#4A5852` — 7.06:1 | `#B5C2BC` — 9.44:1 | `#4A5852` — 7.48:1 |
| Conflicting (reason) | `arrow.left.arrow.right.circle` | `#5E3A9E` — 7.70:1 | `#C9B3F5` — 9.30:1 | `#5E3A9E` — 8.16:1 |
| Barrier | `exclamationmark.triangle.fill` | `#B3261E` — 6.17:1 | `#FF8A80` — 7.61:1 | `#B3261E` — 6.54:1 |
| No data | `circle.dashed` | outline `#4A5852` — 7.06:1 | outline `#B5C2BC` — 9.44:1 | dashed outline, no fill |

Symbol names are proposals; confirm each in the SF Symbols app for the deployment target during Phase 01. Feature icons (stairs, ramp, handrail, door, elevator, restroom, seating) use SF Symbols where an unambiguous symbol exists, otherwise custom glyphs drawn on the same grid.

## 7. Design tokens

### 7.1 Colour

| Token | Light | Dark | Notes (computed contrast) |
|---|---|---|---|
| `canvas` | `#F7F9F5` | `#141C18` | Background |
| `surface` | `#FFFFFF` | `#1E2A24` | Cards and sheets; dark card vs background is only 1.17:1, so cards that act as controls need a border |
| `ink` | `#141C18` | `#F7F9F5` | Primary text — 16.40:1 / 16.40:1 |
| `inkSecondary` | `#5F6B66` | `#A9B6B0` | 5.24:1 on canvas / 8.28:1 on ink |
| `brand` | `#123D32` | `#C7F36B` | Light: forest on canvas 11.40:1; dark: lime on ink 13.61:1 |
| `onBrand` | `#FFFFFF` | `#123D32` | White on forest 12.07:1; forest on lime 9.46:1 |
| `accent` | `#C7F36B` | `#C7F36B` | **Never text on light surfaces** (lime on canvas 1.20:1, on white 1.28:1). Use as a fill behind ink/forest text (ink on lime 13.61:1) or as an accent on dark surfaces |
| `border` | `#6B7872` | `#6E8178` | Essential boundaries ≥ 3:1: 4.35:1 / 4.20:1. Decorative separators use the system separator colour |
| Status colours | see [§6](#6-status-language-colour-and-iconography) | | |

Tokens live in an asset catalog with light/dark variants and are exposed as `Color` extensions in the DesignSystem module. Increased-contrast variants are added in Phase 06 after review.

### 7.2 Typography, spacing, shape, motion

- **Type:** SF Pro through SwiftUI text styles only (`.largeTitle` … `.caption`), so Dynamic Type works everywhere, including accessibility sizes. Measurements use `.monospacedDigit()`. No fixed font sizes.
- **Spacing:** 4-pt grid (4, 8, 12, 16, 24, 32). Layouts reflow to a single column at accessibility text sizes; horizontal chip rows wrap or scroll.
- **Shape:** 12 pt corner radius for cards; system defaults for sheets and buttons.
- **Motion:** short, damped transitions only when they explain a change of place (keyframe → tray, tour node → node). With Reduce Motion: cross-fades or instant changes; panoramas never auto-rotate.
- **Haptics:** success on publish, a light tap when a finding is placed. Haptics are always paired with a visual change and, under VoiceOver, an announcement.

## 8. Accessibility requirements for the app itself

These are acceptance criteria for every phase ([11 §3](11-testing-and-evaluation.md#3-test-layers)):

| Area | Requirement |
|---|---|
| VoiceOver | Every control has a label, value and hint where useful; reading order follows the visual order; custom views (pins, AR labels, hotspots) are accessibility elements; new findings and status changes are announced with `AccessibilityNotification.Announcement`; headings mark sections |
| Alternatives | The map has a list; AR has the findings tray and photo mode; panoramas have the text tour; charts (impact) have text |
| Dynamic Type | All text scales up to the largest accessibility size without truncating key information; tested at default, XL and AX3 |
| Contrast | Text ≥ 4.5:1 (we target ≥ 6:1 for status text); essential non-text boundaries ≥ 3:1; contrast verified for both appearances |
| Colour independence | Every status has a glyph and text |
| Targets | Minimum 44 × 44 pt hit areas (Apple HIG), including pins and hotspots |
| Motion | Respect Reduce Motion; gyro control off by default; no flashing |
| Input | Every gesture (drag to look, tap to place, pinch) has a button alternative; works with Voice Control (visible labels match accessibility labels) and Switch Control |
| One-handed use | Primary actions in the bottom third; sheets instead of top-corner buttons for main actions |
| Hearing | No information conveyed only by sound |
| Cognitive load | One primary action per screen; plain language; consistent terms ("must-have", "suggestion", "confirmed") |
| Automated checks | XCUITest accessibility audits on each main screen (API availability confirmed in [03 §2](03-technical-feasibility.md#2-apple-platform)) plus a manual VoiceOver walkthrough of the demo flow before the demo |

The App Store's Accessibility Nutrition Labels should be completed truthfully once these are verified on a device ([10 §9](10-security-privacy-and-trust.md#9-app-store-requirements)).

## 9. Localization

- **Initial languages: English and Turkish.** English is the development language; Turkish translations ship for every P0 screen. The pitch language follows the event (unconfirmed — see [13 §1](13-hackathon-execution.md#1-assumptions-to-confirm-at-the-start)).
- **Language choice (founder decision 2026-11-27, [ADR-017](17-decisions-and-open-questions.md#adr-017--english-and-turkish-from-day-one)):** the app follows the phone's language by default, and Me → Language offers Türkçe / English regardless of the phone; the change applies when the app is reopened (the footer says so).
- Xcode String Catalogs (`Localizable.xcstrings`) with pluralisation; units through `Measurement` and locale formatting (comma decimals in Turkish: "8,3 %").
- The server sends codes and message keys, never sentences, except author-written text and report exports.
- Catalog labels, reason codes and mitigation keys have entries in both languages before a catalog version ships.
- Turkish-specific: dotted/dotless i casing (`İ`/`ı`) — use locale-aware `uppercased(with:)`; avoid all-caps labels.

## 10. Copy and tone

| Prefer | Avoid |
|---|---|
| "wheelchair user" / "tekerlekli sandalye kullanıcısı" | "wheelchair-bound", "confined to a wheelchair" / "tekerlekli sandalyeye mahkûm" |
| "Steps I can manage" / "Çıkabileceğim basamak" | "Your disability level" |
| "Must-have" / "Olmazsa olmaz" | "Mandatory for disabled users" |
| "Can't confirm — ramp slope not measured" | "Probably fine" |
| "Suggestion — check before saving" | "AI detected" / "Verified by AI" |
| "Not seen in this photo" | "No ramp" |
| "Barrier for your must-haves" | "Inaccessible" (as a blanket verdict) |
| "Community observation, not an official inspection" | "Compliant", "certified", "ADA-approved" |

Tone: direct, practical, warm without pity. Use "you" and "your must-haves"; avoid exclamation marks in status messages.
