import DesignSystem
import Domain
import SpatialKit
import SwiftUI
import UIKit

/// Findings tray (P02-T12, 04 §5.5): the list-based, accessible interface to everything shown in AR — feature,
/// key attribute, limitations, state, and Confirm · Edit · Not this. Presented with medium/large detents.
struct FindingsTray<CaptureFlow: View>: View {
    let model: LensModel
    let captureFlow: (CaptureDraft, @escaping () -> Void) -> CaptureFlow
    let onPlace: () -> Void
    @State private var path: [UUID] = []
    @State private var addPresented = false
    @State private var draft: CaptureDraft?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let result = model.lastResult {
                    Section { ResultSummaryView(model: model, result: result) }
                }
                if model.visibleItems.isEmpty {
                    Section {
                        Text(model.isManualMode
                             ? L("Manual mode: add the features you see. Nothing is sent for analysis.")
                             : L("No saved findings yet. Lens scans on its own; tap Capture for review to send one photo for suggestions you can save."))
                            .foregroundStyle(Color.al.inkSecondary)
                    }
                } else {
                    Section {
                        ForEach(model.visibleItems) { item in
                            FindingRow(model: model, item: item, open: { path.append(item.id) }, onPlace: onPlace)
                        }
                    } header: {
                        // Design-system grey: the system header grey is just under 4.5:1 here (P05-T09 audit).
                        Text(L("Findings")).foregroundStyle(Color.al.inkSecondary)
                    }
                }
                Section {
                    Button {
                        addPresented = true
                    } label: {
                        Label(L("Add feature"), systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("tray.addFeature")
                    Button {
                        draft = model.captureDraft()
                    } label: {
                        Label(L("Save to place"), systemImage: "mappin.and.ellipse")
                    }
                    .disabled(model.confirmedUnpublished.isEmpty || model.captureDraft() == nil)
                    .accessibilityIdentifier("tray.saveToPlace")
                } footer: {
                    if model.confirmedUnpublished.isEmpty {
                        Text(L("Confirm at least one finding to save it to a place."))
                    }
                }
            }
            .navigationTitle(L("Findings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } }
            }
            .navigationDestination(for: UUID.self) { id in
                FindingDetailView(model: model, findingID: id)
            }
        }
        .sheet(isPresented: $addPresented) { AddFeatureSheet(model: model) }
        .sheet(item: $draft, onDismiss: { Task { await model.refreshFromServer() } }) { draft in
            captureFlow(draft) { self.draft = nil }
        }
    }
}

struct ResultSummaryView: View {
    let model: LensModel
    let result: LensModel.ResultSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .top, spacing: Spacing.s) {
                if let evidence = model.evidence[result.frameId], let image = UIImage(data: evidence.jpeg) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(result.count == 0 ? L("Last photo: no features suggested.") : L("\(result.count) suggestions from the last photo"))
                        .font(.subheadline.weight(.semibold))
                    if result.isFixture { RecordedDemoBadge() }
                    if let hint = SceneHint.text(result.sceneQuality) {
                        Label(hint, systemImage: "lightbulb").font(.footnote)
                    }
                }
            }
            if !result.notSeenInFrame.isEmpty {
                let names = result.notSeenInFrame.map { LensText.featureName($0).lowercased() }.joined(separator: ", ")
                Text(L("Not seen in this photo: \(names). That doesn't mean they aren't there."))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if result.notices.contains(.sceneTextIgnored) {
                Text(L("Text in the photo was ignored."))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

enum SceneHint {
    /// Retake prompts for poor images (07 §5.7).
    static func text(_ quality: SceneQuality) -> String? {
        switch quality {
        case .dark: L("Too dark — find more light or move closer.")
        case .blurry: L("Too blurry — hold still and try again.")
        case .obstructed: L("The view is blocked — step around it and try again.")
        case .notRelevant: L("This photo doesn't seem to show a place to check.")
        default: nil
        }
    }
}

struct FindingRow: View {
    let model: LensModel
    let item: LensModel.Item
    let open: () -> Void
    let onPlace: () -> Void

    var body: some View {
        let finding = item.finding
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Button(action: open) {
                HStack(spacing: Spacing.s) {
                    Image(systemName: LensText.featureSymbol(finding.featureType))
                        .frame(width: 28)
                        .foregroundStyle(Color.al.brand)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(LensText.featureName(finding.featureType)).font(.body.weight(.semibold))
                        if let key = LensText.keyAttribute(finding) { Text(key).font(.subheadline) }
                        if !finding.limitations.isEmpty {
                            Text(finding.limitations.map(LensText.limitation).joined(separator: " · "))
                                .font(.footnote)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                        HStack(spacing: Spacing.xs) {
                            ReviewChip(finding: finding)
                            if finding.isFixture { RecordedDemoBadge() }
                            if finding.publicationState == .published {
                                Label(L("Published"), systemImage: "checkmark.seal").font(.caption)
                            }
                        }
                        placementText
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityText)
            .accessibilityHint(L("Opens the details to edit."))

            if finding.publicationState != .published {
                HStack(spacing: Spacing.s) {
                    if !finding.reviewState.isConfirmed {
                        Button(L("Confirm")) { Task { await model.confirm(item.id) } }
                            .buttonStyle(.borderedProminent)
                    }
                    Button(L("Edit"), action: open).buttonStyle(.bordered)
                    Button(L("Not this"), role: .destructive) { Task { await model.reject(item.id) } }
                        .buttonStyle(.bordered)
                }
                .controlSize(.small)
                .disabled(model.busyFindingIDs.contains(item.id))
                if model.mode == .ar, case .notPlaced = item.placement {
                    HStack(spacing: Spacing.s) {
                        Button {
                            model.beginPlacing(item.id)
                            onPlace()
                        } label: { Label(L("Place"), systemImage: "hand.tap") }
                        Button {
                            Task { await model.placeAtCentre(item.id) }
                        } label: { Label(L("Place at centre"), systemImage: "plus.viewfinder") }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
    }

    @ViewBuilder
    private var placementText: some View {
        if model.mode == .ar {
            switch item.placement {
            case .pending: Text(L("Placing marker…")).font(.caption)
            case .placed: Label(L("Marker placed"), systemImage: "mappin.and.ellipse").font(.caption)
            case .notPlaced(let reason): Text(reason.map(LensText.notPlaced) ?? L("Not placed")).font(.caption).foregroundStyle(.orange)
            case .notApplicable: EmptyView()
            }
        }
    }

    private var accessibilityText: String {
        var parts = [LensText.label(item.finding)]
        if item.finding.isFixture { parts.append(L("Recorded demo result")) }
        parts.append(contentsOf: item.finding.limitations.map(LensText.limitation))
        if model.mode == .ar, case .notPlaced = item.placement { parts.append(L("Not placed")) }
        return parts.joined(separator: ", ")
    }
}
