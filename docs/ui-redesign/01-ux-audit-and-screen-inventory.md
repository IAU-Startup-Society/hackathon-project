# 01 — UX audit and screen inventory

> Audited 2026-11-28 02:10–02:40 (+03) on `main` at `fe01af1`, with three other sessions writing to the same checkout.

## 1. Evidence used

| Source | What it is | Limits |
|---|---|---|
| `~/Desktop/accesslens-ekranlar/01…57-*.png` + `_hepsi-tek-sayfa.png` | 57 full-resolution screenshots taken by the founder on 2026-11-28 ~02:02–02:21 (iPhone, iOS 26, English) and their contact sheet | Not in the repository (founder's Desktop). Light mode, standard text size only. Lens camera shots 43–45 are real T Blok frames |
| Source code | Every SwiftUI view in `AccessLens/` and `AccessLensKit/Sources/*Feature`, `DesignSystem/` | Read, not just grepped: Explore, Place, Tour viewer/entry, Lens screen, Profiles, Capture, Me |
| UI tests | `AccessLensUITests/*.swift` incl. `performAccessibilityAudit` policies | Tell us which identifiers and labels are contractual |
| Existing design doc | [../accesslens/04-ux-and-design-system.md](../accesslens/04-ux-and-design-system.md) | Phase 00 design system (forest green `#123D32` + lime) |
| Fresh simulator baseline | Not captured: the shared tree did not build at audit time (another session's in-progress `TourViewerModel` switch). The founder's 57 screenshots, taken 20 minutes earlier from the same code, are the baseline | See [08](08-validation-and-screenshot-review.md) |

## 2. What was wrong (observed, not assumed)

The brief's hypotheses were checked against the screenshots and code. Verdict per hypothesis:

| Hypothesis in the brief | Verdict | Evidence |
|---|---|---|
| Dense lists, nested cards | **Confirmed** | Place page (04–10): "Tours" card contains a bordered tour card ("card in card"); every section is a bordered card with a 3:1 grey outline, so the page reads as a stack of forms |
| Long forms | **Confirmed** | Profile editor (50–54): 14 requirements × importance pickers on one screen is the *first* thing a new user meets after picking a template |
| Repetitive status labels | **Confirmed** | Lime "Demo fixture" capsule appears 3× on the first place screen (header, tour card, "Facts from a demo fixture"); "Confirmed by a contributor · Checked last week" under every single fact (06, 07) |
| Many modal transitions | **Confirmed** | Map pin → modal preview sheet (medium detent) → push place page; Lens: safety sheet → consent sheet → tray sheet → detail sheet → measurement sheet (19–30) |
| Technical findings / engineering language | **Confirmed** | Lens photo mode: "On-device: 5 objects · image only, distance unknown · 1,138 ms" (43–45); Me shows `DEBUG · local 127.0.0.1` as its first section (47) |
| Lens: overlapping labels, repeated alerts, distracting masks | **Confirmed in Live 2.0 shots** (43–45: dashed masks over every object) — since fixed by the Path-First session (single floor indicator, no fills; commit `134fbb7`) | Not re-implemented here |
| Tour viewer: small image inside UI | **Confirmed** | 11, 14, 16: a 4:3 photo letterboxed between a white top bar (Close, Text tour, stop title, three chips) and a white bottom bar; ~45 % of the screen is chrome |
| Explore is a technical map | **Partly** | Map is clean, but the search field sits in a solid band under a navigation bar with a segmented control; pins are status-only discs; the list rows show status/evidence well |

Additional findings not in the brief:

- **Colour semantics:** the lime accent was used for the "Demo fixture" label and for tour hotspots, so the brand colour doubled as a data label.
- **Primary actions** used the system `.borderedProminent` in forest green; the hierarchy between primary/secondary actions differed per screen (borderedProminent, NeutralButtonStyle, plain links).
- **No place imagery exists in the data model** (`PlaceSummary`/`PlaceDetail` have no photo field; tours have photos but no summary thumbnail). A "hero photo" design would have needed invented images — rejected.
- **Turkish copy is polite (*siz*) throughout**; the brief's examples used *sen*. Consistency wins (see [06](06-localization-and-accessibility.md)).

## 3. Screen inventory

Status column: **R** = redesigned in this pass, **S** = restyled through tokens/components only, **L** = locked by another session at the time (sequenced), **K** = kept as is (system UI or out of scope).

| # | Screen / route | Source | User intent | Primary action | Data | Problem (baseline) | Pattern now | States preserved | Status |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Explore map | `ExploreFeature/ExploreView.swift` | Find a place nearby | Select a pin | `GET /v1/places?bbox` or `POST /v1/places/query` (with profile) | Nav bar + solid search band; modal preview | Full-bleed map, floating search + filter, bottom bar (profile chip + Map/List), map controls bottom-right | loading, error+retry (keeps last results), location off, truncated, debounce, deep link from capture | R |
| 2 | Explore pin card | same | Decide whether to open | View place | same | Modal sheet over the tab | Inline floating card, one primary button, close | selection survives push/pop | R |
| 3 | Explore list | same | Browse without the map | Open a row | same | Inset-grouped cards | Plain list, category tile rows, header with count and sort | empty, filtered-empty, truncated, pull to refresh | R |
| 4 | Search results | same | Find by name | Open a row | `GET /v1/places/search` | — | Same row; empty state with hint | search error + retry | R |
| 5 | Filters | same (new) | Narrow the map | Toggle | client-side over loaded places | Did not exist | Menu: "Has an indoor tour" + categories present; applied count as text | — | R (new, client-side only) |
| 6 | Place page | `PlaceFeature/PlaceDetailView.swift` | Can I use this place? | (Explore inside — via tour slot) | `GET /v1/places/{id}`, `POST /v1/suitability/evaluate`, reviews | Stack of bordered cards, triple fixture labels | Identity header, status-striped personal summary, coverage meter, access details grouped per checkpoint (provenance stated once per group when identical) | loading, error, no profile, evaluating, failed eval, fixture | R |
| 7 | All reasons | same | Why? | — | evaluate result | — | Disclosure inside the summary (unchanged logic) | — | S |
| 8 | Fact verification bar | `PlaceFeature/FactVerification.swift` | Contributor confirms/corrects | Still accurate / This is wrong | `POST …/verifications` | — | Unchanged, sits inside the group surface | all | S |
| 9 | Route through the building | `PlaceFeature/RouteChainSection.swift` | See how spots connect | — | `GET /v1/places/{id}/chain` | Numbered text list in a card | Neutral timeline (no status colour: links are not usability evidence) | hidden without links | R |
| 10 | Tour entry | `TourFeature/TourEntryView.swift` | Explore inside | Open tour | `GET /v1/places/{id}/tours` | Card in card | — | — | L (`hackathon-19`) |
| 11 | Tour viewer | `TourFeature/TourViewerView.swift` | See inside | Next stop | `GET /v1/tours/{id}` | Letterboxed photo between white bars; hotspot and link marker overlap (screenshot `09-tour`, this pass) | — | — | L (`hackathon-19`, native 360° work) |
| 12 | Text tour, hotspot card | `TourFeature/TextTourView.swift`, `HotspotCardView.swift` | Non-visual alternative | — | same | — | — | — | L |
| 13 | Lens (live, photo) | `LensFeature/LensScreen.swift`, `PathHUD.swift`, `LiveHUD.swift`, `LiveOverlayView.swift` | Understand surroundings | (automatic) / Capture for review | on-device + `POST /v1/live/frames` | Technical chips, masks | — | consent, pause, background | L (`hackathon-11`, committed `134fbb7`); chrome pass sequenced after |
| 14 | Findings tray, finding detail, measurement, add feature | `LensFeature/FindingsTray.swift`, `FindingViews.swift`, `MeasurementViews.swift` | Review saved findings | Confirm / Edit | scans API | Sheet on sheet | Token restyle only | all | S |
| 15 | Safety card, cloud consent | `LensFeature/CloudConsent.swift` | Informed consent | I understand / Allow | — | — | Token restyle only; wording unchanged | — | S |
| 16 | Capture: place → add place → checkpoint → step-free → links → publish → done, invite | `CaptureFeature/CaptureFlow.swift`, `ConnectStep.swift` | Contribute | Publish / Save privately | places, checkpoints, connections, publish | Mixed button styles; yellow "Recorded demo result" | Native forms kept; primary buttons, canvas, neutral demo label, success tile | draft, invite, duplicates, errors | S |
| 17 | Me | `AccessLens/MeView.swift` | Who am I / settings | Open needs profiles | auth session | Debug build badge first | Profile identity card first, Preferences, Account, build details last | guest/contributor, build badge (UI-tested) | R |
| 18 | Needs profiles list | `ProfileFeature/ProfilesView.swift` | Switch / edit | Make active | Keychain-backed store | Plain rows | Template tiles, active shown by tile + check + "Active" | save failure | R |
| 19 | Template picker | `ProfileFeature/TemplatePickerView.swift` | Choose a starting point | Pick | catalog | Inset list | Step 1 of 2, symbol tiles, privacy footer | — | R |
| 20 | Review your needs (new) | `ProfileFeature/ProfileQuickSetupView.swift` | Save quickly | Save profile | same | Did not exist (template went straight to the 14-row editor) | Step 2 of 2: name, must-haves/important/nice-to-have with **"Default:"** values and "Needs your width" flags; "Customize every need" → full editor | Save stores the identical draft | R (new) |
| 21 | Profile editor (advanced) | `ProfileFeature/ProfileEditorView.swift` | Fine-tune | Save | same | Long form | Kept intact (advanced path); tokens only | validation, delete | S |
| 22 | Profile switcher chip | `ProfileFeature/ProfileSwitcherChip.swift` | Switch profile in context | Menu | same | Clipped at large text in the new bottom bar (audit) | Wraps; bar stacks when needed | — | R |
| 23 | Empty / error / loading | `DesignSystem/StateViews.swift` | — | Retry | — | Plain | Icon disc, bold title, primary Retry | — | R |

## 4. Journeys and avoidable steps (baseline → now)

| Journey | Baseline taps / modal layers | Now | Notes |
|---|---|---|---|
| Launch → see a place on the map → open its page | 3 taps, 1 modal sheet (pin → sheet → Open) | 2 taps, 0 modals (pin → card "View place") | Card keeps the map interactive |
| Create first needs profile | Me → Needs profiles → template → **14-row editor** → width field → Save | Me → Needs profiles → template → **review** → Save profile | Editor still one tap away ("Customize every need"); semantics identical |
| Explore → filter to places with an indoor tour | not possible | 2 taps (Filter → Has an indoor tour) | Client-side over loaded places; no new API |
| Place page → understand provenance | Read the same "Confirmed by a contributor · Checked …" under every fact | Once per checkpoint group when identical | Per-fact provenance kept when facts differ |

## 5. Design debt vs missing functionality

**Design debt (addressed or scheduled):** card-in-card, triple fixture labels, debug info first on Me, mixed button styles, lime as data label, letterboxed tour viewer (scheduled after `hackathon-19`), Lens chrome (scheduled after `hackathon-11`).

**Missing functionality (not built here — would need product/backend work):**

1. **Place photos/thumbnails** — no field in `PlaceSummary`/`PlaceDetail`; tour summaries have no cover image. Needed for a true hero image and list thumbnails.
2. **Origin → destination route planning with alternatives** — the engine route work (`packages/engine/src/route.ts`, `RouteFeature`) is being built by other sessions; this redesign only presents the existing checkpoint chain.
3. **Saved places, contributions list, sign-in** — not implemented in the app; Me does not fake them.
4. **Server-side category filter without a profile** — `GET /v1/places` has no category parameter; filters run client-side on the loaded area.
5. **First-launch onboarding** — the app lets people browse without setup (good); a welcome/permissions primer was not added because location permission is already requested in context by Explore.
