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
| Tour entry ("See inside" / Explore inside) | S | EN/TR/dark/AX screenshots; `cf97bc5` |
| Tour viewer (immersive dark, marker overlap) | S | Overlap unit tests; fixture + 360° UI tests pass; screenshots reviewed locally (venue photos not committed) |
| Lens chrome (scrims, shutter, tokens, photo-mode chips, tab tint) | S (photo mode) | `en-17…19`; live AR mode needs the iPhone |
| Me | S | `en-11` |
| Profiles list, template picker, review step, editor | S | `en-12…16` |
| Capture flow restyle | I | Builds; flow needs a contributor account and is not exercised in screenshots (no test publishing) |
| Turkish | S | `sheet-tr-light` |
| Dark appearance | S | `sheet-en-dark` |
| Accessibility text sizes | S (Accessibility L, EN) | `sheet-en-ax`; pin card condensed at AX sizes |
| Physical iPhone 13 | — | Not run in this session (device use needs the founder) |

## Tests (latest runs, local scheme without the two then-broken targets of another session)

| Suite | Result |
|---|---|
| Unit (Swift Testing), all suites in the local scheme | **195 passed, 0 failed** |
| UI with accessibility audits | **4 pass** (app shell/Explore/Lens/Me; Explore → place → profile switch; tour fixture walkthrough; 360° test pattern) · **4 fail**, all on contrast findings for text under a top bar (place → tour, profile editor, text tour at AX3, Lens finding detail) — details in [08 §3](08-validation-and-screenshot-review.md#3-ui-tests-and-accessibility-audits) |

## Decisions needed from the founder

1. **Accessibility-audit policy for text under iOS 26 bars.** Four UI tests fail only on contrast findings for text partly under a navigation bar (the iOS 26 scroll-edge fade). The repository already tolerates the same finding next to the tab bar in some tests. Aligning the policy (tolerate contrast findings in bar zones; tokens are proven by `DesignSystemTests`) was **not** done here — it weakens a check and is your call.
2. Hide the tab bar while Lens is scanning (needs UI-test changes; `LensScreen(onExit:)` is ready).
3. Place photos / tour cover images in the API (would enable real hero images and thumbnails).
