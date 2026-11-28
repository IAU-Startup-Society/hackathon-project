# 07 — Roadmap

## 1. Sequencing with the other sessions (2026-11-28)

| Area | Owner while in progress | Agreement |
|---|---|---|
| `LensFeature/` HUD, overlay, `PathHUD.swift`, `SpatialKit/` | `hackathon-11` (Path First) | Committed `134fbb7`; this session may restyle chrome only, keeping identifiers, the single floor indicator (no fills), "Observed candidate — not a verified route" wording and "Review (n)". Message before touching `PathHUD.swift` / `LiveOverlayView.swift` |
| `TourFeature/**` (viewer, entry, strings, panorama) | `hackathon-19` (Indoor / 360°) | Hold until they message "committed" |
| `RouteFeature/**`, indoor APIClient, `ExploreTab.swift` slot, `AppDependencies.swift` | `hackathon-19` | Their route section goes into the place page's extra-sections slot (no card wrapper now) |
| `DesignSystem/`, `ExploreFeature/`, `PlaceFeature/` views, `ProfileFeature/`, `CaptureFeature/`, `MeView`, `LanguageSetting` | this session | — |

## 2. Phases

| Phase | Scope | State |
|---|---|---|
| 00 Audit | Inventory, references, baseline, direction | Done |
| 01 Foundations | Tokens (+ high contrast), layout, components, states, fixture label | Done, simulator-verified |
| 02 Discovery | Explore map/list/search/filters/card, place page, route chain | Done, simulator-verified (live local backend, EN) |
| 03 Immersive | Lens chrome pass (scrims, shutter, tokens) | Chrome done; HUD itself by `hackathon-11` |
| 03 Immersive | Tour viewer full-bleed (see §3) | **Blocked** on `hackathon-19` commit |
| 04 Journeys | Me, profiles list, guided creation, capture restyle | Done, simulator-verified (EN) |
| 05 Polish | TR + dark + AX text screenshots, audits, docs, release notes | In progress — see [STATUS](STATUS.md) |

## 3. Tour viewer spec (to implement after `hackathon-19` commits)

Observed in this pass (screenshot `en-09-tour`): the photo is letterboxed between two white bars (~45 % chrome), and the "Entrance" hotspot overlaps the "To the stairs down to floor -1 →" link marker.

1. Full-bleed black stage; photo aspect-fit (never stretched); top overlay on a scrim gradient: Close (round, 44 pt), "Stop 1 of 10", kind tag ("Photo walkthrough" / "360°"), capture date; text-tour toggle as a round icon button with label.
2. Bottom panel (dark surface, expandable): stop title, caption, next-stop buttons as `.alSecondary` on dark; hotspot list as a horizontal row of chips so every observation is reachable without tapping the photo.
3. Markers: keep `AnchoredLayout`; add collision avoidance (if two markers' frames intersect, the later one moves down by its height + 8 pt, then clamps), and render link markers as compact arrow chips.
4. Keep: `tourStopTitle`, `tourClose`, `tourTextToggle`, `tourHotspot-*`, `tourLink-*`, `tourKindLabel`, `tourSampleLabel`, debug-coordinate mode, Reduce Motion fallback, "links are not evidence of usability" (neutral link styling).

## 4. Later (needs product or backend work, not UI)

- Place photos / tour cover image in the contracts → real hero and list thumbnails.
- Saved places; contributions list in Me; sign-in.
- Server-side category filter without a profile.
- Hide the tab bar while Lens is scanning (`LensScreen(onExit:)` from `hackathon-11`, `LensTab` wiring here).
- Marker clustering when a city-scale dataset exists (one real place today).
- AccessCapture has no UI yet for "publish map version" or "add measurement" during capture, although the API exists (found by the integration session `hackathon-8f`, `docs/final-release/`). Measurement entry exists in the Lens finding detail only.
