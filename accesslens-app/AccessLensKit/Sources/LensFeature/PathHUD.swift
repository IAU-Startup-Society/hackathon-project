import DesignSystem
import Domain
import simd
import SpatialKit
import SwiftUI

// AccessLens 3.0 path-first camera HUD (docs/path-first/03-product-and-ux.md §2). One compact top bar, one bottom
// card, everything else in a details sheet. The overlay draws one line on the floor (LiveOverlayView); this file
// supplies the words. Wording rules: never "safe", "clear", "accessible" or "go"; a local passage is a *candidate*.

// MARK: - Top bar

/// Status · profile · pause · options. Replaces the Live 2.0 tracking chip + LIVE chip + profile chip + pause row and
/// the separate Lens options button.
struct PathTopBar: View {
    @Bindable var live: LiveLensController
    let model: LensModel
    let restartTracking: () -> Void
    let showDetails: () -> Void
    var onExit: (() -> Void)?
    @State private var aboutPresented = false

    var body: some View {
        VStack(spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                if let onExit { LensCloseButton(action: onExit) }
                LiveStatusChip(live: live)
                profileMenu
                Spacer(minLength: 0)
                Button {
                    live.isPaused ? live.resume() : live.pause()
                } label: {
                    Image(systemName: live.isPaused ? "play.fill" : "pause.fill")
                        .font(.headline)
                        .frame(width: HitArea.minimum, height: HitArea.minimum)
                        .background(.black.opacity(0.6), in: Circle())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel(live.isPaused ? L("Resume scanning") : L("Pause scanning"))
                .accessibilityIdentifier("lens.live.pause")
                optionsMenu
            }
            if live.showMeasurements { LiveDiagnosticsPanel(live: live) }
        }
        .padding(.top, Spacing.xs)
        .sheet(isPresented: $aboutPresented) { LiveAboutSheet() }
    }

    private var profileLabel: String { live.needs.profileName ?? L("Wheelchair (default)") }

    private var profileMenu: some View {
        Menu {
            Section(L("Assess for")) {
                Button {
                    live.setOverride(nil)
                } label: {
                    Label(live.hasActiveProfile ? L("My profile: \(live.profileNeeds.profileName ?? "")") : L("Wheelchair (default)"),
                          systemImage: live.overrideTemplate == nil ? "checkmark" : "person.crop.circle")
                }
                ForEach(ProfileTemplateKey.allCases.filter { $0 != .custom }, id: \.self) { key in
                    Button {
                        live.setOverride(key)
                    } label: {
                        Label(LiveText.templateName(key), systemImage: live.overrideTemplate == key ? "checkmark" : "figure.roll")
                    }
                }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: "figure.roll").accessibilityHidden(true)
                Text(profileLabel).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: HitArea.minimum)
            .background(.black.opacity(0.6), in: Capsule())
            .foregroundStyle(.white)
        }
        .accessibilityLabel(L("Assessing for \(profileLabel)"))
        .accessibilityHint(L("Choose whose needs the passage is checked for."))
        .accessibilityIdentifier("lens.live.profile")
    }

    private var optionsMenu: some View {
        Menu {
            Button(action: showDetails) { Label(L("Details"), systemImage: "list.bullet.below.rectangle") }
            Section(L("Alerts")) {
                Toggle(L("Vibrate when the way is blocked"), isOn: $live.hapticsEnabled)
                Toggle(L("Speak changes"), isOn: $live.spokenAlertsEnabled)
            }
            Section(L("Cloud descriptions")) {
                Button { live.decideLiveCloud(allow: live.liveCloudConsent != .allowed) } label: {
                    Label(live.liveCloudConsent == .allowed ? L("Live cloud analysis: on") : L("Live cloud analysis: off"), systemImage: "icloud")
                }
                Button { Task { await model.reviewConsent() } } label: {
                    Label(model.consent == .allowed ? L("Cloud analysis: on") : L("Cloud analysis: off"), systemImage: "icloud.and.arrow.up")
                }
            }
            Section {
                Button { model.setMode(.photo) } label: { Label(L("Switch to photo mode"), systemImage: "photo") }
                Button(action: restartTracking) { Label(L("Restart tracking"), systemImage: "arrow.clockwise") }
                Button { model.showSafetyCard() } label: { Label(L("Safety note"), systemImage: "exclamationmark.shield") }
                Button { aboutPresented = true } label: { Label(L("About live detection"), systemImage: "info.circle") }
            }
            Section(L("Developer")) {
                Toggle(L("Show objects outside the path"), isOn: Binding(get: { live.pipeline.diagnosticMode }, set: { live.pipeline.diagnosticMode = $0 }))
                Toggle(L("Show measurements"), isOn: $live.showMeasurements)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(width: HitArea.minimum, height: HitArea.minimum)
                .background(.black.opacity(0.6), in: Circle())
                .foregroundStyle(.white)
        }
        .accessibilityLabel(L("Lens options"))
        .accessibilityIdentifier("lens.options")
    }
}

// MARK: - Bottom card

/// What the passage card says: one title, one line, and an optional relevant thing. Pure (unit-tested).
struct PassageSummary: Equatable {
    enum Tone: Equatable { case candidate, blocked, limited, neutral }
    var title: String
    var detail: String
    var tone: Tone
    var symbol: String

    static func make(_ a: PassageAssessment, status: LiveLensController.Status, needs: MobilityNeeds) -> PassageSummary {
        switch status {
        case .paused: return PassageSummary(title: L("Paused"), detail: L("Nothing is analysed while paused."), tone: .neutral, symbol: "pause.circle")
        case .starting: return PassageSummary(title: L("Starting…"), detail: L("Point the camera at the floor ahead."), tone: .neutral, symbol: "hourglass")
        case .trackingLimited:
            return PassageSummary(title: L("Tracking limited"), detail: L("Move the phone slowly. No passage is shown until tracking recovers."), tone: .limited, symbol: "move.3d")
        case .unavailable, .cloudOnly:
            return PassageSummary(title: L("No passage analysis"), detail: L("On-device floor analysis is not available on this phone or build."), tone: .limited, symbol: "exclamationmark.circle")
        case .live, .liveLocalOnly, .liveCloudLimited: break
        }
        switch a {
        case .candidate(let p):
            let title = switch p.bend {
            case .none: L("Possible passage ahead")
            case .left: L("Possible passage ahead, bending left")
            case .right: L("Possible passage ahead, bending right")
            }
            return PassageSummary(title: title, detail: endText(p.end, atM: p.endForwardM, needs: needs), tone: .candidate, symbol: "point.topleft.down.to.point.bottomright.curvepath")
        case .blocked(let end, let at, _):
            let title = switch end {
            case .levelChange: needs.stepFreeRequired ? L("Stairs ahead — not step-free") : L("Level change ahead")
            case .doorway: L("Doorway ahead — not checked")
            case .narrowing: L("Too narrow ahead for \(cm(needs))")
            case .person: L("Someone is in the way")
            case .obstacle: L("The way ahead is blocked")
            case .notObservedFurther, .rangeLimit: L("Floor not seen further")
            }
            return PassageSummary(title: title, detail: L("At about \(metres(at)). Scan left and right for another way."), tone: .blocked, symbol: "hand.raised")
        case .noObservedStart:
            return PassageSummary(title: L("Point the camera at the floor"), detail: L("No floor seen near you yet. Tilt the phone down a little."), tone: .neutral, symbol: "arrow.down.to.line")
        case .imageOnly(.passage(let p)):
            let what = switch p.end {
            case .obstacle, .person: L("Something stands on the floor ahead.")
            case .levelChange: L("Stairs are visible ahead.")
            case .doorway: L("A doorway is visible ahead.")
            default: L("No distances until the floor is measured.")
            }
            return PassageSummary(title: L("Floor seen ahead"), detail: what + " " + L("Move the phone slowly so the floor can be measured."), tone: .limited, symbol: "camera.metering.unknown")
        case .imageOnly(.insufficientFloor):
            return PassageSummary(title: L("Floor not visible"), detail: L("Tilt the camera down toward the floor."), tone: .neutral, symbol: "arrow.down.to.line")
        case .unavailable:
            return PassageSummary(title: L("Looking for the floor…"), detail: L("Move the phone slowly."), tone: .neutral, symbol: "hourglass")
        }
    }

    static func endText(_ end: PassageEnd, atM: Double, needs: MobilityNeeds) -> String {
        switch end {
        case .notObservedFurther: L("Floor seen to about \(metres(atM)). Width not verified.")
        case .rangeLimit: L("Floor seen beyond \(metres(atM)). Width not verified.")
        case .obstacle: L("Something stands in the way at about \(metres(atM)).")
        case .person: L("A person is in the way at about \(metres(atM)).")
        case .levelChange: needs.stepFreeRequired ? L("Stairs at about \(metres(atM)) — not step-free.") : L("Level change at about \(metres(atM)).")
        case .doorway: L("Doorway at about \(metres(atM)) — its width and door are not checked.")
        case .narrowing: L("Narrows at about \(metres(atM)) — may be narrower than \(cm(needs)).")
        }
    }

    static func metres(_ m: Double) -> String { String(format: "%.1f m", max(0, m)) }
    static func cm(_ needs: MobilityNeeds) -> String { "\(Int((needs.corridorWidthM * 100).rounded())) cm" }
}

/// Positive accessibility features described by the live cloud analysis (ramps, elevators, handrails…) — listed as
/// candidates with what still needs checking; never drawn as a route.
struct PositiveFeature: Equatable, Identifiable {
    var id: String { category + (side ?? "") }
    var category: String
    /// "left" / "ahead" / "right" only when the observation has a box from the latest analysed frame.
    var side: String?

    /// Ramps, elevators and handrails described by the cloud. A side (left/ahead/right) is given only when the
    /// observation has a box and the camera turned less than ~15° since that frame; otherwise no direction is claimed.
    static func from(_ cloudOnly: [CloudOnlyObservation], hints: [SemanticHint], currentPose: simd_float4x4?) -> [PositiveFeature] {
        var out: [PositiveFeature] = []
        let positives: Set<String> = ["ramp", "elevator", "handrail"]
        for c in cloudOnly where positives.contains(c.observation.category) && c.observation.impact != "level_change" {
            let stillAligned = currentPose.map { OverlayProjection.rotationAngle(from: c.frame.cameraTransform, to: $0) < 0.26 } ?? false
            let side: String? = stillAligned ? c.box.map { b in b.center.x < 0.38 ? "left" : (b.center.x > 0.62 ? "right" : "ahead") } : nil
            let f = PositiveFeature(category: c.observation.category, side: side)
            if !out.contains(where: { $0.category == f.category }) { out.append(f) }
        }
        for h in hints where positives.contains(h.category) && !out.contains(where: { $0.category == h.category }) {
            out.append(PositiveFeature(category: h.category, side: nil))
        }
        // Ramps first: the step-free alternative matters most.
        return out.sorted { ($0.category == "ramp" ? 0 : 1) < ($1.category == "ramp" ? 0 : 1) }
    }

    var text: String {
        let name = LiveText.cloudCategoryName(category)
        let check: String = switch category {
        case "ramp": L("slope and width not verified")
        case "elevator": L("whether it works is not verified")
        default: L("not verified")
        }
        switch side {
        case "left": return L("\(name) candidate on the left — \(check)")
        case "right": return L("\(name) candidate on the right — \(check)")
        case "ahead": return L("\(name) candidate ahead — \(check)")
        default: return L("\(name) candidate seen — \(check)")
        }
    }
}

struct PassageCard: View {
    @Bindable var live: LiveLensController
    let showDetails: () -> Void

    var body: some View {
        let summary = PassageSummary.make(live.pipeline.passage, status: live.status, needs: live.needs)
        let relevant = live.pipeline.items.first { $0.style == .obstruction || $0.style == .potential }
        let positives = PositiveFeature.from(live.pipeline.cloudOnly, hints: live.pipeline.items.compactMap(\.track.semantic), currentPose: live.pipeline.currentPose)
        VStack(spacing: Spacing.xs) {
            if live.shouldOfferCloud { LiveCloudOffer(live: live) }
            Button(action: showDetails) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        Image(systemName: summary.symbol).foregroundStyle(color(summary.tone)).accessibilityHidden(true)
                        Text(summary.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up").font(.caption.weight(.bold)).opacity(0.7).accessibilityHidden(true)
                    }
                    Text(summary.detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    if let item = relevant {
                        Label(LiveText.label(item), systemImage: item.style == .obstruction ? "exclamationmark.triangle.fill" : "exclamationmark.circle")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(item.style == .obstruction ? Color.red : Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let first = positives.first {
                        Label(first.text, systemImage: "checkmark.circle")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.al.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(L("Observed candidate — not a verified route"))
                        .font(.caption2)
                        .opacity(0.75)
                }
                .padding(Spacing.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: Radius.card))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(L("Opens details"))
            .accessibilityIdentifier("lens.live.summary")
        }
    }

    private func color(_ t: PassageSummary.Tone) -> Color {
        switch t {
        case .candidate: Color.al.accent
        case .blocked: .red
        case .limited: .orange
        case .neutral: .white
        }
    }
}

/// The one-time live-cloud opt-in (unchanged wording from Live 2.0).
struct LiveCloudOffer: View {
    let live: LiveLensController

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(L("Add cloud descriptions while scanning?")).font(.subheadline.weight(.semibold))
            Text(L("On-device detection works without this. If you allow it, a small frame is sent every few seconds while Lens is scanning, analysed by the AI service and not stored. Faces should not be in view."))
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(L("Allow")) { live.decideLiveCloud(allow: true) }.buttonStyle(.borderedProminent)
                Button(L("Not now")) { live.decideLiveCloud(allow: false) }.buttonStyle(.bordered)
            }
        }
        .padding(Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.card))
        .accessibilityIdentifier("lens.live.cloudOffer")
    }
}

// MARK: - Details sheet

struct PassageDetailsSheet: View {
    @Bindable var live: LiveLensController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(L("Passage")) {
                    let s = PassageSummary.make(live.pipeline.passage, status: live.status, needs: live.needs)
                    Text(s.title).font(.headline)
                    Text(s.detail)
                    if let p = live.pipeline.passage.passage {
                        InfoLine(L("Floor first seen"), L("about \(PassageSummary.metres(p.startForwardM)) ahead"))
                        InfoLine(L("Narrowest observed width"), L("about \(Int((p.narrowestEstimateM * 100).rounded())) cm (camera estimate, not a measurement)"))
                        InfoLine(L("Floor reference"), supportText(p.support))
                    }
                    InfoLine(L("Analysis width"), live.needs.widthIsPersonal
                        ? L("\(PassageSummary.cm(live.needs)) from your profile")
                        : L("\(PassageSummary.cm(live.needs)) (not your measurement)"))
                    Text(L("This is a passage the camera observed, not a verified route. It stops where the floor is not seen. Nothing flagged does not mean the way is clear. Stop in a safe place before checking."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                let relevant = live.pipeline.items.filter { $0.style == .obstruction || $0.style == .potential }
                if !relevant.isEmpty {
                    Section(L("In or at the end of the passage")) {
                        ForEach(relevant) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(LiveText.label(item)).font(.subheadline.weight(.semibold))
                                if let a = item.track.assessment {
                                    Text(LiveText.explanation(a, needs: live.needs)).font(.caption).foregroundStyle(.secondary)
                                }
                                if item.track.instance.mayBeGroup {
                                    Text(L("May be several objects close together.")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                let positives = PositiveFeature.from(live.pipeline.cloudOnly, hints: live.pipeline.items.compactMap(\.track.semantic), currentPose: live.pipeline.currentPose)
                if !positives.isEmpty {
                    Section(L("Possibly helpful features")) {
                        ForEach(positives) { Text($0.text) }
                    }
                }
                let others = live.pipeline.cloudOnly.filter { $0.observation.impact != "none_apparent" && $0.observation.impact != "positive_access_feature" }
                if !others.isEmpty {
                    Section(L("Also described by cloud analysis (not located)")) {
                        ForEach(others) { c in Text(LiveText.cloudCategoryName(c.observation.category)) }
                    }
                }
                Section {
                    Text(L("Live observations are not saved. Use Capture for review to save something to a place."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(L("Details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
        }
    }

    private func supportText(_ s: FloorSupport) -> String {
        switch s {
        case .classifiedFloorPlane: L("Floor plane found by ARKit")
        case .horizontalPlane: L("Horizontal plane found by ARKit")
        case .estimatedPlane: L("Estimated floor plane (rough)")
        }
    }
}

private struct InfoLine: View {
    let title: String
    let value: String
    init(_ title: String, _ value: String) { self.title = title; self.value = value }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Leaves the full-screen camera (host-provided; e.g. back to Explore when the tab bar is hidden).
struct LensCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.headline)
                .frame(width: HitArea.minimum, height: HitArea.minimum)
                .background(.black.opacity(0.6), in: Circle())
                .foregroundStyle(.white)
        }
        .accessibilityLabel(L("Close Lens"))
        .accessibilityIdentifier("lens.close")
    }
}
