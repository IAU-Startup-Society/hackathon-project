# STATUS — UI redesign

> **Last updated:** 2026-11-28 ~04:00 (+03) · session `hackathon-fe` · branch `main` (shared checkout; commits local, **not pushed**)
>
> Commits: `876dc73` (design system, Explore, place page, profiles, Me, capture, Lens chrome follow-ups, docs). Most of the Lens chrome itself landed inside `hackathon-11`'s `381077c`, which committed the whole `LensScreen.swift` including this session's then-uncommitted hunks (recorded by them in `docs/path-first/STATUS.md`); `HEAD` compiled again from `876dc73`.

Levels: **P** proposed · **I** implemented (builds) · **S** simulator-verified (rendered and reviewed in screenshots, tests run) · **D** physical-device-verified.

| Area | Level | Evidence / notes |
|---|---|---|
| Design tokens (+ dark, + Increase Contrast) | S | `DesignSystemTests` (contrast for every text token × surface × appearance) pass |
| Components, states, fixture label | S | Rendered across all screens below |
| Explore — map, pins, card, filters, search | S | Live local API, real T Blok data, EN light (`en-01…03`, `en-10`) |
| Explore — list | S | `en-03`; plural rules |
| Place page | S | `en-04…08`; provenance grouping; route chain hidden for T Blok (no links from the entrance in data) |
| Tour entry ("See inside" / Explore inside) | I | Builds; screenshot pass pending |
| Tour viewer (immersive dark, marker overlap) | I | Unit test for overlap; screenshot pass pending |
| Lens chrome (scrims, shutter, tokens, photo-mode chips, tab tint) | S (photo mode) | `en-17…19`; live AR mode needs the iPhone |
| Me | S | `en-11` |
| Profiles list, template picker, review step, editor | S | `en-12…16` |
| Capture flow restyle | I | Builds; flow needs a contributor account and is not exercised in screenshots (no test publishing) |
| Turkish | I | Strings added with translations; TR screenshot pass pending |
| Dark appearance | I | Tokens tested; screenshot pass pending |
| Accessibility text sizes | I | Layouts adapt; AX screenshot pass pending |
| Physical iPhone 13 | — | Not run in this session (device use needs the founder) |

## Tests (latest runs, local scheme without the two then-broken targets of another session)

| Suite | Result |
|---|---|
| Unit (Swift Testing): DesignSystem, Explore, Place, Profile, Capture, Domain, Lens, Tour | pass (see [08](08-validation-and-screenshot-review.md) for counts) |
| UI `testTabsExploreListAndBuildBadge` (audits Explore list, Lens, Me) | **pass** |
| UI `testExploreListPlaceDetailAndProfileSwitch` (audits) | **pass** |
| UI `testPlaceToTourToHotspotObservationCard` | **fail — contrast audit** on text under the navigation bar after the test's swipe (see 08 §3) |
| UI `testCreateProfileFromTemplate` | **fail — contrast audit** on the editor's first header just below the navigation bar (see 08 §3) |
| UI `testLensFindingDetailMeasurementAudits` | failed once on a row under the sheet's navigation bar; suspected cause (dark tab-bar scheme leaking into sheets) removed — re-run pending |

## Decisions needed from the founder

1. **Accessibility-audit policy for text under iOS 26 bars.** Three UI tests fail only on contrast findings for text partly under a navigation bar (the iOS 26 scroll-edge fade). The repository already tolerates the same finding next to the tab bar in some tests. Aligning the policy (tolerate contrast findings in bar zones; tokens are proven by `DesignSystemTests`) was **not** done here — it weakens a check and is your call.
2. Hide the tab bar while Lens is scanning (needs UI-test changes; `LensScreen(onExit:)` is ready).
3. Place photos / tour cover images in the API (would enable real hero images and thumbnails).
