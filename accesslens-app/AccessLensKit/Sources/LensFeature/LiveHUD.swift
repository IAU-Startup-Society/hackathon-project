import DesignSystem
import Domain
import SpatialKit
import SwiftUI

/// Top status row for live scanning: LIVE/PAUSED chip, profile used for the assessment, pause/resume.
struct LiveStatusRow: View {
    @Bindable var live: LiveLensController
    @State private var aboutPresented = false

    var body: some View {
        VStack(spacing: Spacing.xs) {
            row
            if live.showMeasurements { LiveDiagnosticsPanel(live: live) }
        }
        .sheet(isPresented: $aboutPresented) { LiveAboutSheet() }
    }

    private var row: some View {
        HStack(spacing: Spacing.xs) {
            LiveStatusChip(live: live)
            Menu {
                Section(L("Assess for")) {
                    Button {
                        live.setOverride(nil)
                    } label: {
                        Label(live.profileNeeds.profileName.map { L("My profile: \($0)") } ?? L("No profile (general)"),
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
                Section(L("Alerts")) {
                    Toggle(L("Vibrate for things in the path"), isOn: $live.hapticsEnabled)
                    Toggle(L("Speak alerts"), isOn: $live.spokenAlertsEnabled)
                }
                Section(L("Cloud descriptions")) {
                    Button { live.decideLiveCloud(allow: live.liveCloudConsent != .allowed) } label: {
                        Label(live.liveCloudConsent == .allowed ? L("Live cloud analysis: on") : L("Live cloud analysis: off"), systemImage: "icloud")
                    }
                    if live.liveCloudConsent == .allowed {
                        Button { live.refreshNow() } label: { Label(L("Refresh now"), systemImage: "arrow.clockwise") }
                    }
                }
                Toggle(L("Show objects outside the path"), isOn: Binding(get: { live.pipeline.diagnosticMode }, set: { live.pipeline.diagnosticMode = $0 }))
                Toggle(L("Show measurements"), isOn: $live.showMeasurements)
                Button { aboutPresented = true } label: { Label(L("About live detection"), systemImage: "info.circle") }
            } label: {
                HStack(spacing: Spacing.xxs) {
                    Image(systemName: "figure.roll").accessibilityHidden(true)
                    Text(live.needs.profileName ?? L("General")).font(.caption.weight(.semibold)).lineLimit(1)
                }
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
                .frame(minHeight: HitArea.minimum)
                .background(.black.opacity(0.6), in: Capsule())
                .foregroundStyle(.white)
            }
            .accessibilityLabel(L("Assessing for \(live.needs.profileName ?? L("General"))"))
            .accessibilityHint(L("Choose whose needs to assess for, and alert settings."))
            .accessibilityIdentifier("lens.live.profile")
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
        }
    }
}

struct LiveStatusChip: View {
    let live: LiveLensController

    var body: some View {
        let status = live.status
        HStack(spacing: Spacing.xxs) {
            Circle().fill(dotColor(status)).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(LiveText.statusTitle(status)).font(.caption.weight(.bold)).lineLimit(1)
            if live.lastCloudIsFixture, live.cloud != .off {
                Image(systemName: "play.rectangle").accessibilityLabel(L("Demo result"))
            }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .frame(minHeight: HitArea.minimum)
        .background(.black.opacity(0.6), in: Capsule())
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lens.live.status")
    }

    private func dotColor(_ s: LiveLensController.Status) -> Color {
        switch s {
        case .live: .green
        case .liveLocalOnly, .liveCloudLimited, .trackingLimited, .cloudOnly, .starting: .yellow
        case .paused: .gray
        case .unavailable: .red
        }
    }
}

/// Bottom area: status detail, the one-time live-cloud opt-in, and up to three relevant findings.
struct LiveSummary: View {
    @Bindable var live: LiveLensController

    var body: some View {
        VStack(spacing: Spacing.xs) {
            if let detail = LiveText.statusDetail(live.status, cloud: live.cloud) {
                Label(detail, systemImage: "info.circle")
                    .font(.footnote)
                    .padding(Spacing.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.card))
                    .accessibilityIdentifier("lens.live.detail")
            }
            if live.shouldOfferCloud {
                cloudOffer
            }
            findings
        }
    }

    private var cloudOffer: some View {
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

    @ViewBuilder
    private var findings: some View {
        let relevant = live.pipeline.items.filter { ($0.track.assessment?.state ?? .outsideEstimatedPath) != .outsideEstimatedPath }
        let cloudOnly = live.pipeline.cloudOnly.filter { $0.observation.impact != "none_apparent" }
        if live.status == .live || live.status == .liveLocalOnly || live.status == .liveCloudLimited || live.status == .trackingLimited || live.status == .cloudOnly {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if relevant.isEmpty && cloudOnly.isEmpty {
                    Text(L("Nothing flagged right now. This does not mean the way is clear."))
                        .font(.footnote)
                } else {
                    ForEach(relevant.prefix(3)) { item in
                        row(item)
                    }
                    if !cloudOnly.isEmpty {
                        Text(L("Also described by cloud analysis (not located): \(cloudOnly.prefix(3).map { LiveText.cloudCategoryName($0.observation.category) }.joined(separator: ", "))"))
                            .font(.caption)
                    }
                }
            }
            .padding(Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: Radius.card))
            .foregroundStyle(.white)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("lens.live.summary")
        }
    }

    private func row(_ item: LiveRenderItem) -> some View {
        let a = item.track.assessment
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: symbol(item.style)).foregroundStyle(color(item.style)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(LiveText.label(item)).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let a {
                    Text(source(item) + " " + LiveText.explanation(a, needs: live.needs))
                        .font(.caption2)
                        .lineLimit(2)
                        .opacity(0.85)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LiveText.label(item) + ". " + source(item) + " " + (a.map { LiveText.explanation($0, needs: live.needs) } ?? ""))
    }

    private func source(_ item: LiveRenderItem) -> String {
        if let s = item.track.semantic { return s.isFixture ? L("On-device + demo cloud result.") : L("On-device + cloud.") }
        return L("On-device.")
    }

    private func symbol(_ s: OverlayStyle) -> String {
        switch s {
        case .obstruction: "exclamationmark.triangle.fill"
        case .potential: "exclamationmark.circle"
        case .positive: "checkmark.circle"
        case .unknown, .neutral: "questionmark.circle"
        }
    }

    private func color(_ s: OverlayStyle) -> Color {
        switch s {
        case .obstruction: .red
        case .potential: .orange
        case .positive: .green
        case .unknown, .neutral: .white
        }
    }
}
