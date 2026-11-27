import DesignSystem
import Domain
import SpatialKit
import SwiftUI
import UIKit

/// Picker over an optional value with "Not determined" for `nil` (unknown stays unknown).
struct OptionalPicker<Value: Hashable & CaseIterable>: View where Value.AllCases: RandomAccessCollection {
    let title: String
    @Binding var selection: Value?
    let label: (Value) -> String
    var segmented = false

    var body: some View {
        Picker(title, selection: $selection) {
            Text(L("Not determined")).tag(Value?.none)
            ForEach(Array(Value.allCases), id: \.self) { value in
                Text(label(value)).tag(Value?.some(value))
            }
        }
        .modifier(PickerStyleModifier(segmented: segmented))
    }

    private struct PickerStyleModifier: ViewModifier {
        let segmented: Bool
        func body(content: Content) -> some View {
            if segmented { content.pickerStyle(.segmented) } else { content.pickerStyle(.menu) }
        }
    }
}

/// Native controls for the attributes that apply to a feature type (04 §5.6). No measurements, ever.
struct AttributeEditor: View {
    let type: FeatureType
    @Binding var attributes: FindingAttributes

    var body: some View {
        let keys = type.attributeKeys
        if keys.contains(.visibleStepCount) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Stepper(value: stepBinding, in: 0...60) {
                    if let n = attributes.visibleStepCount {
                        Text(L("\(n) visible steps"))
                    } else {
                        Text(L("Visible steps: not determined"))
                    }
                }
                .accessibilityValue(attributes.visibleStepCount.map { L("\($0) visible steps") } ?? L("Not determined"))
                Text(L("More may be out of frame."))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true) // wraps at large text sizes (P05-T09 audit)
            }
        }
        if keys.contains(.allStepsVisible) {
            Picker(L("All steps visible?"), selection: $attributes.allStepsVisible) {
                Text(L("Not sure")).tag(Bool?.none)
                Text(L("Yes")).tag(Bool?.some(true))
                Text(L("No")).tag(Bool?.some(false))
            }
        }
        if keys.contains(.handrailLeft) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(L("Handrail on the left")).font(.subheadline)
                OptionalPicker(title: L("Handrail on the left"), selection: $attributes.handrailLeft, label: LensText.handrail, segmented: true)
            }
        }
        if keys.contains(.handrailRight) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(L("Handrail on the right")).font(.subheadline)
                OptionalPicker(title: L("Handrail on the right"), selection: $attributes.handrailRight, label: LensText.handrail, segmented: true)
            }
        }
        if keys.contains(.sides) {
            OptionalPicker(title: L("Handrail side"), selection: $attributes.sides, label: LensText.handrailSides)
        }
        if keys.contains(.doorOperation) {
            OptionalPicker(title: L("How the door opens"), selection: $attributes.doorOperation, label: LensText.doorOperation)
        }
        if keys.contains(.condition) {
            OptionalPicker(title: L("Surface"), selection: $attributes.condition, label: LensText.surfaceCondition)
        }
        if keys.contains(.kind) {
            OptionalPicker(title: L("What is it?"), selection: $attributes.kind, label: LensText.obstructionKind)
        }
        if keys.contains(.blocksPassage) {
            OptionalPicker(title: L("Is it in the way?"), selection: $attributes.blocksPassage, label: LensText.blocksPassage)
        }
        if keys.contains(.status) {
            OptionalPicker(title: L("Working right now? (your answer)"), selection: $attributes.status, label: LensText.operational)
        }
        if keys.contains(.stepFreeRoute) {
            Picker(L("Way in without steps? (your answer)"), selection: $attributes.stepFreeRoute) {
                Text(L("Not sure")).tag(StepFreeRoute?.none)
                Text(L("Yes")).tag(StepFreeRoute?.some(.yes))
                Text(L("No")).tag(StepFreeRoute?.some(.no))
            }
            if attributes.stepFreeRoute == .yes {
                OptionalPicker(title: L("How?"), selection: $attributes.via, label: LensText.via)
            }
        }
        if keys.contains(.designated) {
            Toggle(L("Marked as an accessible restroom (your answer)"), isOn: Binding(
                get: { attributes.designated == true },
                set: { attributes.designated = $0 ? true : nil }
            ))
        }
    }

    private var stepBinding: Binding<Int> {
        Binding(
            get: { attributes.visibleStepCount ?? 0 },
            set: { attributes.visibleStepCount = $0 == 0 ? nil : $0 }
        )
    }
}

/// The evidence photo with the suggested region outlined (2D boxes in photo mode, 04 §5.6, 09 §5).
struct EvidenceImage: View {
    let evidence: LensModel.Evidence
    let regions: [(id: UUID, box: RegionBox, highlighted: Bool)]
    var showRegions = true

    var body: some View {
        if let image = UIImage(data: evidence.jpeg) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .overlay {
                    if showRegions {
                        GeometryReader { geo in
                            ForEach(regions, id: \.id) { region in
                                let rect = CGRect(
                                    x: region.box.x0 * geo.size.width, y: region.box.y0 * geo.size.height,
                                    width: region.box.width * geo.size.width, height: region.box.height * geo.size.height
                                )
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(region.highlighted ? Color.yellow : Color.white.opacity(0.8), style: StrokeStyle(lineWidth: region.highlighted ? 4 : 2, dash: region.highlighted ? [] : [6, 4]))
                                    .shadow(color: .black.opacity(0.6), radius: 1)
                                    .frame(width: rect.width, height: rect.height)
                                    .position(x: rect.midX, y: rect.midY)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(L("Evidence photo"))
                .accessibilityHint(showRegions ? L("The suggested area is outlined.") : "")
        }
    }
}

/// Finding detail (04 §5.6, P02-T12): evidence with region toggle, type, attributes, limitations,
/// **Confirm / Not this / Save**. "AI suggestion — check before saving" until a person confirms.
struct FindingDetailView: View {
    let model: LensModel
    let findingID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var type: FeatureType = .stairs
    @State private var attributes = FindingAttributes()
    @State private var showRegion = true
    @State private var loaded = false
    @State private var measurementSheet = false

    var body: some View {
        if let item = model.item(findingID) {
            Form {
                header(item)
                if let frameId = item.frameId, let evidence = model.evidence[frameId] {
                    Section {
                        EvidenceImage(
                            evidence: evidence,
                            regions: item.finding.region.map { [(item.id, $0, true)] } ?? [],
                            showRegions: showRegion
                        )
                        .listRowInsets(EdgeInsets())
                        if item.finding.region != nil {
                            Toggle(L("Show suggested area"), isOn: $showRegion)
                        }
                    }
                }
                Section {
                    Picker(L("Type"), selection: $type) {
                        ForEach(FeatureType.pickable, id: \.self) { t in
                            Label(LensText.featureName(t), systemImage: LensText.featureSymbol(t)).tag(t)
                        }
                    }
                    AttributeEditor(type: type, attributes: $attributes)
                } header: {
                    SectionHeader(text: L("Feature"))
                }
                if !item.finding.limitations.isEmpty || item.finding.visibility != nil {
                    Section {
                        if let visibility = item.finding.visibility {
                            Text(LensText.visibility(visibility))
                        }
                        ForEach(item.finding.limitations, id: \.self) { Text(LensText.limitation($0)) }
                    } header: {
                        SectionHeader(text: L("What the photo can't show"))
                    }
                }
                MeasurementsSection(model: model, item: item, addPresented: $measurementSheet)
                if model.mode == .ar, item.finding.reviewState != .rejected {
                    PlacementSection(model: model, item: item)
                }
                if let error = model.actionError {
                    Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                }
                if item.finding.publicationState == .published {
                    Section { Label(L("Published"), systemImage: "checkmark.seal") }
                } else if item.finding.reviewState != .rejected {
                    actions(item)
                }
            }
            .navigationTitle(LensText.featureName(item.finding.featureType))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $measurementSheet) {
                AddMeasurementSheet(model: model, findingID: item.id, quantities: model.measurableQuantities(item.id))
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                type = item.finding.featureType
                attributes = item.finding.attributes
            }
        } else {
            ContentUnavailableView(L("Finding not available"), systemImage: "questionmark.square")
        }
    }

    @ViewBuilder
    private func header(_ item: LensModel.Item) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if item.finding.isUnconfirmedSuggestion {
                    Label(L("AI suggestion — check before saving"), systemImage: "sparkles")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                }
                HStack(spacing: Spacing.xs) {
                    ReviewChip(finding: item.finding)
                    if item.finding.isFixture { RecordedDemoBadge() }
                }
            }
        }
    }

    @ViewBuilder
    private func actions(_ item: LensModel.Item) -> some View {
        let busy = model.busyFindingIDs.contains(item.id)
        Section {
            Button {
                Task {
                    if await model.confirm(item.id, editedType: type, editedAttributes: attributes.restricted(to: type)) { dismiss() }
                }
            } label: {
                Label(L("Confirm"), systemImage: "checkmark.circle").frame(maxWidth: .infinity, minHeight: HitArea.minimum)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint(L("Confirms this feature as you see it on site."))
            Button {
                Task { if await model.save(item.id, type: type, attributes: attributes.restricted(to: type)) { dismiss() } }
            } label: {
                Label(L("Save"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity, minHeight: HitArea.minimum)
            }
            .buttonStyle(.bordered)
            .accessibilityHint(L("Saves your changes to the type and details."))
            Button(role: .destructive) {
                Task { if await model.reject(item.id) { dismiss() } }
            } label: {
                Label(L("Not this"), systemImage: "xmark.circle").frame(maxWidth: .infinity, minHeight: HitArea.minimum)
            }
            .buttonStyle(.bordered)
            .accessibilityHint(L("Removes this suggestion."))
        }
        .disabled(busy)
        .listRowBackground(Color.clear)
    }
}

/// "Not placed" + **Place** (tap) + **Place at centre** (works with VoiceOver and Switch Control).
struct PlacementSection: View {
    let model: LensModel
    let item: LensModel.Item
    var onPlace: (() -> Void)?

    var body: some View {
        Section(L("Marker")) {
            switch item.placement {
            case .pending:
                Label(L("Placing marker…"), systemImage: "scope")
            case .placed:
                Label(L("Marker placed"), systemImage: "mappin.and.ellipse")
            case .notApplicable:
                Text(L("Photo mode has no markers."))
            case .notPlaced(let reason):
                Text(reason.map(LensText.notPlaced) ?? L("Not placed"))
                Button {
                    model.beginPlacing(item.id)
                    onPlace?()
                } label: {
                    Label(L("Place"), systemImage: "hand.tap")
                }
                .accessibilityHint(L("Then tap the feature in the camera view."))
                Button {
                    Task { await model.placeAtCentre(item.id) }
                } label: {
                    Label(L("Place at centre"), systemImage: "plus.viewfinder")
                }
                .accessibilityHint(L("Places the marker where the centre of the camera points."))
            }
        }
    }
}

/// Manual "Add feature" (also the whole of manual mode, 10 §5).
struct AddFeatureSheet: View {
    let model: LensModel
    @Environment(\.dismiss) private var dismiss
    @State private var type: FeatureType = .entrance
    @State private var attributes = FindingAttributes()
    @State private var useShownPhoto = true
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L("Type"), selection: $type) {
                        ForEach(FeatureType.pickable, id: \.self) { t in
                            Label(LensText.featureName(t), systemImage: LensText.featureSymbol(t)).tag(t)
                        }
                    }
                    AttributeEditor(type: type, attributes: $attributes)
                } footer: {
                    Text(L("Add what you see on site. Leave details as \"Not determined\" when you aren't sure."))
                }
                if model.mode == .photo, model.shownFrameId != nil {
                    Toggle(L("Use the current photo as evidence"), isOn: $useShownPhoto)
                }
                if let error = model.actionError {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                }
            }
            .navigationTitle(L("Add feature"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Add")) {
                        saving = true
                        Task {
                            let frame = model.mode == .photo && useShownPhoto ? model.shownFrameId : nil
                            let added = await model.addManual(type: type, attributes: attributes, evidenceFrameId: frame)
                            saving = false
                            if added != nil { dismiss() }
                        }
                    }
                    .disabled(saving)
                }
            }
        }
    }
}

/// List section header in the design-system grey: the system header grey is just under 4.5:1 on the grouped
/// background (P05-T09 accessibility audit, finding detail).
struct SectionHeader: View {
    let text: String
    var body: some View {
        Text(text).foregroundStyle(Color.al.inkSecondary)
    }
}
