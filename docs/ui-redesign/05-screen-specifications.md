# 05 — Screen specifications

Identifiers listed are contractual (UI tests or other sessions depend on them) and were kept.

## 1. Explore (`ExploreFeature/ExploreView.swift`, `ExplorePlaceViews.swift`)

**Purpose:** find a place and judge it at a glance. **Primary action:** select a place.

Layout, top to bottom:

1. Floating header (no navigation bar): search field "Where are you going?" (`explore.search`, grows with Dynamic Type, clear button) + filter button (`explore.filter`; label "Filters", value "N applied" / "None applied"). Notices below it: location off (+ Settings), load error (+ Retry, keeps last results), search error, truncated results.
2. Content: full-bleed map (POIs hidden so our pins read; scale view only) or plain list.
3. Bottom bar (thumb reach): selected place card (map mode) · compass + my-location (map mode, nothing selected) · profile chip + Map/List segmented control (`explore.mode`). Stacks vertically when it does not fit (large text).

Pins (`pin-<id>`): 34 pt (44 pt selected, with name label) disc with white halo. Personal result → status glyph on status colour (+ amber dot for gaps). No profile → category glyph on ink. Unassessed → dashed ring. Fixture → "FX" tag. VoiceOver label: name, status, lead reason, evidence, fixture.

Place card: category tile, name, category · distance (hidden under 20 m), status line, lead reason, indoor-tour tag, fixture label, evidence line, **View place** (`explore.preview.open`), close (`explore.preview.close`).

List: header "Places in this area" + "N places · nearest first / sorted by name" (plural rules in EN). Row (`explore.row-<id>`): category tile, name, category · distance, status (omitted without a profile), lead reason, tour tag, fixture label, evidence.

States: loading (spinner), empty area ("No places with info here yet" + hint), filtered empty ("No places match your filters" + hint), search empty, errors as notices.

## 2. Place page (`PlaceFeature/PlaceDetailView.swift`, `RouteChainSection.swift`)

**Purpose:** "Can I use this place?" **Primary action:** explore inside (tour slot) when a tour exists.

1. Header: lime category tile, name as large title (header trait), "Category · Updated …", fixture tags. The navigation bar shows the name only after the header scrolls away.
2. **For your needs** card: profile chip; status (`place.status`) as glyph + bold words + 4 pt status-colour top stripe; lead reason (`place.leadReason`); "Use this entrance: …" on a subtle tile; coverage meter; fixture note; **See all reasons** disclosure (`place.allReasons`, rows `reason-R..`, `inactive-R..`).
3. Extra sections slot (tour entry; route section from the indoor session) — not wrapped, each styles itself.
4. **Access details** (was "What's here"): subtitle "The same for everyone — not personalised."; one surface per checkpoint with type glyph; rows label/value; provenance once per group when identical, else per row; Still accurate / This is wrong for contributors; verification note.
5. **Route through the building** (`place.routeChain`, `chain-step-N`): numbered nodes on a neutral rail; "Linked from … by …"; up to 3 key facts; "Not linked yet: …". Never coloured as a result.
6. **Visitor experiences**: step-free summary + up to 3 reviews.
7. Sources line.

States: loading, error + retry, no profile, evaluating, evaluation failed + retry.

## 3. Me (`AccessLens/MeView.swift`, `ProfileFeature/ProfilesView.swift`, `AccessLens/LanguageSetting.swift`)

Sections in order: **Needs profile card** (`me.needsProfiles`: lime template tile, "Needs profiles", "For: <name>" or "Not set up", template line) · **Preferences** (language picker `languagePicker`) · **Account** (session role) · **This build** (version, data source, `buildBadge` with API host — presenter information, last).

## 4. Needs profiles

- List: rows with template tile (lime when active), name, "✓ Active", template line, Edit (`profiles.row.<name>`, `profiles.edit.<name>`, `profiles.add`).
- **Step 1 of 2 — How do you get around?** (`templatePicker`, cards `template.<key>`): symbol tile, template name, its top three needs with importance, chevron; privacy footer with lock glyph.
- **Step 2 of 2 — Review your needs** (new): template tile, title, "Starting point: … Numbers below are template defaults, not measurements of you."; name field (`profileReview.name`); groups Must-haves / Important / Nice to have with "Default: …" values or the amber "Needs your width" flag; notice that measurement-based needs stay off until added; **Save profile** (`profileReview.save`, disabled without a name) and **Customize every need** (`profileReview.customize`) → existing editor.
- Editor: unchanged behaviour; picks up tokens.

## 5. Capture (`CaptureFeature/*`)

Native forms kept. Primary buttons → `.alPrimary`; canvas background on every step; tint `brand`; "Recorded demo result" → neutral dashed tag; Done screen: success tile (lime check-seal when published, subtle lock when private), **View place** primary and **Done** secondary.

## 6. Lens, tour viewer — see [07](07-roadmap.md)

Sequenced after the Path-First and Panorama sessions commit; specs there.
