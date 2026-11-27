import DesignSystem
import Domain
import SwiftUI

/// Names and formatting for measurements (P04-T10, 04 §5.6). Numbers follow the locale ("8,5 cm" in Turkish).
enum MeasurementText {
    static func quantity(_ q: MeasurementQuantity) -> String {
        switch q {
        case .clearWidth: L("Clear width")
        case .slope: L("Slope")
        case .stepHeight: L("Step height")
        case .stepCount: L("Number of steps")
        case .thresholdHeight: L("Threshold height")
        case .turningDiameter: L("Turning space (diameter)")
        case .rampLength: L("Ramp length")
        case .unknown: L("Other measurement")
        }
    }

    static func unit(_ u: MeasurementUnit) -> String {
        switch u {
        case .cm: L("cm")
        case .mm: L("mm")
        case .percent: L("percent")
        case .degrees: L("degrees")
        case .count: L("steps")
        case .unknown(let raw): raw
        }
    }

    static func method(_ m: MeasurementMethod) -> String {
        switch m {
        case .tapeMeasure: L("Tape measure")
        case .laserMeasure: L("Laser measure")
        case .digitalLevel: L("Digital level")
        case .inclinometerApp: L("Inclinometer app")
        case .arMeasureLidar: L("AR measuring (LiDAR)")
        case .arMeasure: L("AR measuring")
        case .visualEstimate: L("Visual estimate")
        case .venueDeclared: L("Declared by the venue")
        case .unknown: L("Other method")
        }
    }

    static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }

    /// "90 cm", "%8,5" / "8.5%", "4,5°", "4".
    static func value(_ value: Double, _ unit: MeasurementUnit, locale: Locale = .current) -> String {
        switch unit {
        case .percent: (value / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(locale))
        case .degrees: number(value, locale: locale) + "°"
        case .count: number(value, locale: locale)
        case .cm, .mm, .unknown: number(value, locale: locale) + " " + self.unit(unit)
        }
    }

    /// "90 cm (±1)".
    static func value(_ m: RecordedMeasurement, locale: Locale = .current) -> String {
        let text = value(m.value, m.unit, locale: locale)
        guard let u = m.uncertainty, u > 0 else { return text }
        return text + " (±" + number(u, locale: locale) + ")"
    }
}

/// One recorded measurement in the finding detail.
struct MeasurementRow: View {
    let measurement: RecordedMeasurement

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(MeasurementText.quantity(measurement.quantity) + ": " + MeasurementText.value(measurement))
                .font(.body.weight(.semibold))
            Text(MeasurementText.method(measurement.method))
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
            if !measurement.usedForResults {
                Label(L("Kept, but not used for personal results."), systemImage: "info.circle")
                    .font(.footnote)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// "Add measurement" (04 §5.6): quantity (only those valid for the feature type), value, unit, method, ± uncertainty.
struct AddMeasurementSheet: View {
    let model: LensModel
    let findingID: UUID
    let quantities: [MeasurementQuantity]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var quantity: MeasurementQuantity = .clearWidth
    @State private var unit: MeasurementUnit = .cm
    @State private var method: MeasurementMethod = .tapeMeasure
    @State private var valueText = ""
    @State private var uncertaintyText = ""
    @State private var saving = false
    @State private var started = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L("What did you measure?"), selection: $quantity) {
                        ForEach(quantities, id: \.self) { Text(MeasurementText.quantity($0)).tag($0) }
                    }
                    .accessibilityIdentifier("measurement.quantity")
                }
                Section {
                    TextField(L("Value"), text: $valueText)
                        .keyboardType(quantity == .stepCount ? .numberPad : .decimalPad)
                        .accessibilityLabel(L("Value in \(MeasurementText.unit(unit))"))
                        .accessibilityIdentifier("measurement.value")
                    if quantity.units.count > 1 {
                        Picker(L("Unit"), selection: $unit) {
                            ForEach(quantity.units, id: \.self) { Text(MeasurementText.unit($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityLabel(L("Unit"))
                    } else {
                        LabeledContent(L("Unit"), value: MeasurementText.unit(unit))
                    }
                    if quantity != .stepCount {
                        TextField(L("± uncertainty (optional)"), text: $uncertaintyText)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel(L("Plus or minus, in \(MeasurementText.unit(unit)), optional"))
                    }
                } header: {
                    Text(L("Value"))
                } footer: {
                    if !valueText.isEmpty, value == nil {
                        Text(L("Enter a number, for example \(MeasurementText.number(8.5, locale: locale))."))
                    }
                }
                Section {
                    Picker(L("How did you measure?"), selection: $method) {
                        ForEach(MeasurementMethod.manualEntry, id: \.self) { Text(MeasurementText.method($0)).tag($0) }
                    }
                } footer: {
                    Text(L("Measurements with a tape or level are used for personal results; visual estimates are not."))
                }
                if let error = model.measurementError {
                    Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                }
            }
            .navigationTitle(L("Add measurement"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Save")) {
                        guard let measurement else { return }
                        saving = true
                        Task {
                            let ok = await model.addMeasurement(findingID, measurement)
                            saving = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(measurement == nil || saving)
                    .accessibilityIdentifier("measurement.save")
                }
            }
            .onAppear {
                guard !started else { return }
                started = true
                model.measurementError = nil
                if let first = quantities.first { select(first) }
            }
            .onChange(of: quantity) { _, q in select(q) }
        }
    }

    private func select(_ q: MeasurementQuantity) {
        quantity = q
        if !q.units.contains(unit) { unit = q.units.first ?? .cm }
        if q == .slope, !(method == .digitalLevel || method == .inclinometerApp) { method = .digitalLevel }
        if q != .slope, method == .digitalLevel || method == .inclinometerApp { method = .tapeMeasure }
    }

    private var value: Double? { MeasurementNumber.parse(valueText, locale: locale) }

    private var measurement: NewMeasurement? {
        guard let value else { return nil }
        let uncertainty: Double?
        if uncertaintyText.trimmingCharacters(in: .whitespaces).isEmpty || quantity == .stepCount {
            uncertainty = nil
        } else {
            guard let u = MeasurementNumber.parse(uncertaintyText, locale: locale) else { return nil }
            uncertainty = u
        }
        let m = NewMeasurement(quantity: quantity, value: value, unit: unit, method: method, uncertainty: uncertainty)
        return MeasurementQuantity.allCases.contains(quantity) && quantity.units.contains(unit)
            && (0...100_000).contains(value) && (quantity != .stepCount || value.rounded() == value) ? m : nil
    }
}

/// Measurements section of the finding detail. The add sheet is presented by `FindingDetailView`
/// on the Form, not here: a `.sheet` on a `Section` is applied to every row, and inside the findings
/// tray sheet that dismissed the tray instead of opening the measurement sheet (P05-T09 finding).
struct MeasurementsSection: View {
    let model: LensModel
    let item: LensModel.Item
    @Binding var addPresented: Bool

    var body: some View {
        let quantities = model.measurableQuantities(item.id)
        if !quantities.isEmpty {
            Section {
                ForEach(model.measurements[item.id] ?? []) { MeasurementRow(measurement: $0) }
                Button {
                    addPresented = true
                } label: {
                    Label(L("Add measurement"), systemImage: "ruler").frame(minHeight: HitArea.minimum)
                }
                .accessibilityIdentifier("finding.addMeasurement")
            } header: {
                Text(L("Measurements")).foregroundStyle(Color.al.inkSecondary)
            } footer: {
                // Design-system grey: the system footer grey is just under 4.5:1 on the grouped background (P05-T09).
                Text(L("Optional. Only add what you measured on site.")).foregroundStyle(Color.al.inkSecondary)
            }
        }
    }
}
