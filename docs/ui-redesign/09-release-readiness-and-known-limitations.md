# 09 — Release readiness and known limitations

**Not App Store-ready on this evidence.** Everything below is simulator evidence (iPhone 17e simulator, iOS 26.4, 390×844 — the iPhone 13 class size); nothing was verified on the physical iPhone 13 in this session.

## 1. Not verified

| Item | Why | How to verify |
|---|---|---|
| Live AR Lens chrome over a real camera feed | Simulator has no camera | iPhone 13 at T Blok: scan, pause/resume, Review (n), capture for review |
| Turkish, dark mode, accessibility sizes on every screen | Screenshot pass for EN light first; others listed in [STATUS](STATUS.md) | `RedesignScreenshotTests` with `TEST_RUNNER_AL_SCREENSHOT_LANG=tr`, `xcrun simctl ui <id> appearance dark`, `…_AL_SCREENSHOT_TEXT=UICTContentSizeCategoryAccessibilityXL` |
| VoiceOver walkthrough | Needs a person | Explore → pin card → place page → Explore inside → back; Me → new profile |
| Increase Contrast | Tokens tested in code; not rendered | Settings › Accessibility › Display › Increase Contrast |
| Capture → publish | Needs a contributor account; no test publishing without authorisation | Founder with an invite code, on a test place |
| Performance | No measurements taken; no claims made | Instruments on device (Lens frame pacing is owned by the Path-First session) |

## 2. Known limitations

1. **Contrast audits under iOS 26 bars** — see [08 §3](08-validation-and-screenshot-review.md#3-ui-tests-and-accessibility-audits). Decision needed.
2. **No place imagery** in the data model → intentional no-image header (category tile).
3. **Filters are client-side** over the places loaded for the visible area.
4. **Tab bar stays visible in Lens** (tinted lime there); hiding it needs test changes.
5. **Route planning** (origin → destination, alternatives) is not part of this redesign; the place page shows the checkpoint chain and the indoor session's route section.
6. Stale strings ("What's here", "Location off — showing campus", "Choose a starting point") remain in catalogs until Xcode prunes them; harmless.

## 3. Demo runbook (simulator)

1. Backend: the shared device server on `127.0.0.1:3310` must be running (`accesslens-backend`: `pnpm build && pnpm start`).
2. Build and run scheme **AccessLens** on an iPhone 17e simulator; set location: `xcrun simctl location <id> set 40.989583,28.796667`.
3. Explore opens on the campus map → tap the T Blok pin → card → **View place**.
4. Place page: "Can't confirm your must-haves" (for the seeded "Me" profile), lead reason, entrance tile, coverage; scroll to **See inside** → **Explore inside** → tour (dark immersive) → Close.
5. Switch profile with the **For: Me** chip → result re-evaluates.
6. Me → Needs profiles → + → *How do you get around?* → *Review your needs* → Save profile.
7. Lens → consent → photo mode (Simulator) → shutter → demo image → Review (n).

Without a backend: launch with `-ALUseFixtureServices YES -ALSeedProfiles YES` (all data labelled "Demo fixture").
