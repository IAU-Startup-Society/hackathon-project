# 04 — iOS validation

## 1. What this session could run: nothing on iOS

| Attempt | Result |
|---|---|
| `xcodebuild test -scheme AccessLens` on own simulator `AL Final (17e)`, own DerivedData | ❌ build stopped before compiling: *Plugin "OpenAPIGenerator" … must be enabled before it can be used* (environment, not code) |
| Same with `-skipPackagePluginValidation` (the flag every other session's runbook uses) | **denied by this session's permission policy** — not worked around |
| Library schemes `SpatialKit`, `Domain`, `DesignSystem`, `ProfileFeature` (no plugin) | not configured for the test action |
| `-scheme AccessLensKit-Package -only-testing:SpatialKitTests -only-testing:DomainTests` | ❌ same plugin gate (APIClient is in the package graph) |

So **no iOS test count in this release is from this session.** To run the full suite yourself (≈ 10–15 min, own simulator):

```bash
cd ~/dev/hackathon/accesslens-app
xcodebuild test -project AccessLens.xcodeproj -scheme AccessLens \
  -destination 'id=88ECADF2-DB46-4A7F-8176-E14043958641' \
  -derivedDataPath DerivedData/final -skipPackagePluginValidation
```

Or open the project in Xcode once and click *Trust & Enable* for OpenAPIGenerator; after that the flag is not needed.

## 2. Results recorded by other sessions (their runs, not re-verified)

| Target | Result | Source |
|---|---|---|
| SpatialKitTests | 128 pass | [path-first/08](../path-first/08-test-and-performance-report.md) |
| LensFeatureTests | 41 pass | same |
| UI `testLensFindingDetailMeasurementAudits` | pass | same |
| UI `testTabsExploreListAndBuildBadge` | failed: "Text clipped" on *Set your needs* (Explore under redesign) | same |
| RouteFeature / TourFeature / viewer | see [indoor-platform/09 §4](../indoor-platform/09-test-and-performance-report.md); `testTextTourAtAX3` contrast failure attributed to then-uncommitted colour tokens | indoor session |
| UI `testCreateProfileFromTemplate()` (redesign scheme, 03:34) | failed: "Contrast failed" | `DerivedData/ui` result bundle of `hackathon-fe` |
| **After the final redesign commits (`50b45eb`)** — unit tests | **195 pass** | `hackathon-fe`, its simulator |
| same — UI tests with accessibility audits | **4 pass / 4 fail**; all 4 failures are contrast findings on text under the iOS 26 top bars (place → tour, profile editor, text tour AX3, Lens finding detail). Audit policy unchanged — **a founder decision** ([ui-redesign/08 §3](../ui-redesign/08-validation-and-screenshot-review.md)) | `hackathon-fe` |

The contrast and clipping failures are on screens the redesign session is changing right now; its owner asked that audit policies not be loosened. They are listed as open in [08](08-known-limitations-and-blockers.md).

## 3. Physical device

`xcrun devicectl list devices` 03:33: **Furkan iPhone'u — iPhone 13 (iPhone14,5) — unavailable.** Nothing was installed. Physical-device verification: **none**.

## 4. iPhone checklist for your return (in order)

1. Connect, unlock, trust; `xcrun devicectl list devices` → *available*.
2. Wait until `hackathon-fe` has committed (or confirm it is fine to build its working tree), then `accesslens-app/scripts/live-eval/device-run.sh` (scheme *AccessLens Demo*, metrics on).
3. Safari on the phone: tunnel `/v1/health` → ok.
4. Explore → T Blok → place page, photo walkthrough, route section ("not connected" today).
5. Fixture → *Plan a route* E1 → R101 with Wheelchair and with no needs; start navigation; file a test report.
6. Lens: scenes D1–D10 in [path-first/09 §3](../path-first/09-demo-and-runbook.md) (corridor line, chair, glass door, stairs, profile switch, airplane mode, 10-min metrics run).
7. Leave Lens and come back 3× — camera indicator must go off each time.
8. AccessCapture: add one checkpoint and one connection on T Blok (real, only what you checked), then `pnpm graph:publish … ` dry run shows it.
9. VoiceOver + largest Dynamic Type pass over Explore, Place, Route, Lens card.
