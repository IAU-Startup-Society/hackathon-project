# 04 — Information architecture and user journeys

## 1. Tabs (unchanged: confirmed by the audit)

| Tab | EN / TR | Contains | Does not contain |
|---|---|---|---|
| Explore | Explore / Keşfet | Map ⇄ list, search, filters, pin card, place page → tour, route chain, facts, reviews, verification | Separate tabs for AccessMap / AccessView / AccessPath (they are places *inside* Explore) |
| Lens | Lens / Lens | Full-screen camera, path-first HUD, capture for review, findings, contribution flow (sheet) | — |
| Me | Me / Ben | Active needs profile (first), profiles, preferences (language), account, build details (last) | Fake saved-places or contributions lists (not implemented in the app) |

## 2. Navigation rules

1. Native `NavigationStack` per tab; standard back; swipe-back works, and every screen also has a visible back/close.
2. **No sheet on a sheet** for primary journeys. The Explore pin preview is now an inline card (was a modal sheet). Remaining stacked sheets are in Lens (tray → detail → measurement), owned by the Path-First session; listed in [07](07-roadmap.md).
3. Full-screen covers only for immersive content (tour viewer), always with a visible Close.
4. State that survives navigation: Explore map position, selection, filters, search text, list/map mode (all `@State` on the tab's root, which lives as long as the tab).
5. Deep link kept: capture "View place" → switches to Explore and pushes the place page (`openPlace` binding).

## 3. Progressive disclosure on the place page

| Level | Shown | Where |
|---|---|---|
| 1. Conclusion | Personal status (glyph + words + colour stripe), the one lead reason, which entrance to use | Top card |
| 2. Completeness | "Evidence answers 4 of your 8 needs" + segmented meter | Same card, below |
| 3. Reasons | Every requirement grouped Must-haves / Important / Nice to have, with tier and date | "See all reasons" disclosure |
| 4. Evidence | Facts per checkpoint with provenance (stated once per group when identical), verification actions for contributors | "Access details" |
| 5. Sources | Contributor vs venue-declared counts | Footer line |

Safety-critical information is never pushed below level 1: a barrier for a must-have is the status itself (engine output, not re-derived in the view).

## 4. Journeys

### 4.1 Discover → decide → explore inside (primary)

1. Explore opens on the map at the campus (or the person's location). Pins: status glyph on status colour with a profile; category glyph on ink without one.
2. Tap a pin → card with name, category · distance, status, lead reason, "Indoor tour" tag, **View place**.
3. Place page: conclusion first; the tour entry ("Explore inside") directly under it; then access details.
4. Back → map with the same position, selection cleared, filters kept.

### 4.2 Personalise

Me → Needs profiles → **How do you get around?** (step 1 of 2) → **Review your needs** (step 2 of 2: name, needs with *Default:* values, items that need a measurement flagged) → Save profile. Or **Customize every need** → full editor (unchanged).

### 4.3 Narrow the map

Filter button → "Has an indoor tour" and/or categories present in the area → applied count shown on the button (as text and with the lime selected state) → Clear filters.

### 4.4 Contribute (unchanged structure)

Lens → capture for review → Findings → Save to place → (place / add place) → checkpoint → step-free question → links → review and publish → done → View place.
