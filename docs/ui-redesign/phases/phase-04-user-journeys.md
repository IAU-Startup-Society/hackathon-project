# Phase 04 — User journeys (Me, profiles, capture)

| | |
|---|---|
| Scope | Me, needs profiles list, guided profile creation, editor (tokens only), switcher chip, capture flow restyle |
| Source files | `AccessLens/MeView.swift`, `LanguageSetting.swift`; `ProfileFeature/ProfilesView.swift`, `TemplatePickerView.swift`, `ProfileQuickSetupView.swift` (new), `ProfileStrings.swift`, `ProfileSwitcherChip.swift`, `ProfileEditorView.swift` (one modifier), catalog; `CaptureFeature/CaptureFlow.swift`, `ConnectStep.swift`; UI tests `ProfilesUITests.swift` |
| Status | **Implemented — simulator-verified (EN)** |

## Domain semantics preserved

- "Save profile" on the review step saves the exact `StoredProfile` draft the editor would start from (`ProfilesModel.draft(from:name:)` → `save`). No importance, parameter or three-state value is changed; template numbers are shown as **Default:**; requirements that need a personal measurement are flagged ("Needs your width") and stay inactive exactly as before.
- The full editor is unchanged in behaviour; it is one tap away ("Customize every need").
- Profiles remain on the phone; the privacy text is unchanged.

## Changes

- Me: needs-profile identity card first; language (no duplicate header); account; build details compacted into one row at the end (the build badge used to be the first thing on Me).
- Profiles list: template tiles, active = lime tile + check + "Active".
- "Set your needs" chip: charcoal primary-action style (lime is reserved for selection); wraps at large sizes; the Explore bottom bar stacks at accessibility sizes.
- Capture: native forms kept; `.alPrimary` actions, canvas background on every step, neutral demo label, success tile on Done.

## Tests

`ProfileFeatureTests` pass. `ProfilesUITests.testCreateProfileFromTemplate` updated for step 2 (asserts the "Default: Maximum 0 steps" labelling, audits the review screen, then exercises the editor's width validation as before) — result in [08 §3](../08-validation-and-screenshot-review.md).
