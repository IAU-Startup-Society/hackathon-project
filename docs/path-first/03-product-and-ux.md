# 03 — Product and UX (path first)

> **Principle:** Path first. Obstacles second. Evidence before confidence.
> Primary user: a wheelchair user. Secondary: walker, cane, crutches, older adults, stroller, temporary restrictions.

## 1. Modes and what each may claim

| Mode | What it shows | What it may never claim | Owner |
|---|---|---|---|
| **Live Lens — local passage awareness** | An *observed candidate passage* on the floor, why it stops, at most one relevant object, possibly helpful features (ramp candidates…) | That a way is safe, clear, accessible or verified; widths, slopes or step heights as measurements; a route to a destination | this work (LensFeature, SpatialKit) |
| **AccessPath — mapped indoor routing** | A route over a published, reviewed indoor graph for a profile, or an explicit "no verified route" with reasons | Routes through unknown or unverified edges as verified | indoor-platform session ([docs/indoor-platform/](../indoor-platform/), `RouteFeature`) |
| AccessMap / AccessView | Places, facts, reviews, tours (unchanged) | — | existing |

A locally observed candidate passage and a verified mapped route are **different entities** and are worded differently everywhere ("Observed candidate — not a verified route").

## 2. Lens hierarchy (implemented)

```
┌──────────────────────────────────────────────┐
│ ● LIVE   ♿ Manual wheelchair       ⏸   ⋯     │  one top bar (status · profile · pause · options)
│                                              │
│              (camera, unpainted)             │
│                    ┄┄┄┄                      │  one thin dashed lime line on the floor
│                    ┆                         │  (world-anchored), ending in a stop bar:
│                ━━━━━━━━  ← red: object/stairs │  white dotted = floor not seen further
│               ▁▁▁ Chair                      │  at most ONE object: line where it meets the floor
│ ┌──────────────────────────────────────────┐ │
│ │ ⤴ Possible passage ahead             ⌃   │ │  one card (tap → details sheet)
│ │ Something stands in the way at ~2.4 m.   │ │
│ │ ⚠ Chair · in the estimated path · 2.4 m  │ │
│ │ ✓ Ramp candidate on the left — slope and │ │
│ │   width not verified                     │ │
│ │ Observed candidate — not a verified route│ │
│ └──────────────────────────────────────────┘ │
│  [Review (n)]      ( capture )      [Add]    │  capture for review stays; AR/Photo moved to ⋯
└──────────────────────────────────────────────┘
```

- **Top bar:** `LIVE / Live · on-device only / Paused / Tracking limited / …` (one chip; the separate tracking chip is gone), a readable profile label (template name such as *Manual wheelchair*, the profile's own name only for custom profiles, *Wheelchair (default)* when there is no profile), pause/resume, and one options menu (details, alerts, cloud consent, photo mode, restart tracking, safety note, about, developer toggles).
- **Floor indicator:** one dashed lime line (brand accent; lime is a selection colour, never "verified") with a soft halo, and a stop bar coloured and dashed by reason — dotted white (*not seen further*), solid red (*object, person, stairs*), dashed orange (*doorway, narrowing*). No arrows or chevrons: a local candidate is not an instruction.
- **Objects:** only one, and only if it is in or at the end of the passage, drawn as the line where it meets the floor plus its short name. No filled masks; no outlines of off-path furniture. Developer view (*Show objects outside the path*) restores masks, outlines and cloud boxes for diagnosis.
- **Card:** title + one line + optional relevant object + optional first positive feature + the candidate disclaimer. Text wraps (no truncation of essential instructions). Tap → **details sheet**: passage facts (first floor seen at, narrowest observed width as *camera estimate, not a measurement*, floor reference), analysis width and its source, objects in/at the end of the passage with explanations, "may be several objects close together" when applicable, possibly helpful features, cloud-only observations (not located), and "Live observations are not saved".
- **Saved vs live:** the bottom-left button is now **Review (n)** — captured suggestions for review — so it no longer reads as a count of what is on the camera.

## 3. Card states (exact English; Turkish in the LensFeature catalog)

| Passage state | Title | Detail |
|---|---|---|
| candidate, floor not seen further | Possible passage ahead (bending left/right) | Floor seen to about X m. Width not verified. |
| candidate, ends at object / person | Possible passage ahead | Something stands in the way at about X m. / A person is in the way at about X m. |
| candidate, ends at stairs | Possible passage ahead | Stairs at about X m — not step-free. (profile step-free) / Level change at about X m. |
| candidate, ends at doorway / narrowing | Possible passage ahead | Doorway at about X m — its width and door are not checked. / Narrows at about X m — may be narrower than 90 cm. |
| blocked | The way ahead is blocked · Stairs ahead — not step-free · Doorway ahead — not checked · Too narrow ahead for 90 cm · Someone is in the way | At about X m. Scan left and right for another way. |
| no floor near the person | Point the camera at the floor | No floor seen near you yet. Tilt the phone down a little. |
| image only (no plane / tracking) | Floor seen ahead | (what is seen) Move the phone slowly so the floor can be measured. — **never metres** |
| tracking limited | Tracking limited | Move the phone slowly. No passage is shown until tracking recovers. |

Wording rules: never "safe", "clear", "accessible", "go"; distances are "about"; widths from the camera are "camera estimate, not a measurement"; the analysis width says whose it is.

## 4. Alerts

Optional haptic + spoken notice only when the passage changes between *candidate* and *blocked* (≥ 4 s apart), plus the Live 2.0 per-object alert for a confirmed obstruction (≥ 4 s, same object ≤ once per 20 s). No per-frame alerts. The details sheet says to stop in a safe place before checking; the app never asks anyone to test an unverified hazard.

## 5. Not done in the Lens UI (and why)

- **Hiding the tab bar** during scanning: the tab bar and Lens tab live in the app target, which the UI-redesign session owns today; needs an exit closure (agreed to sequence after their commit).
- **Destination selection** in Lens: mapped routing is the indoor-platform session's `RouteFeature`; Lens shows no destination arrows.
