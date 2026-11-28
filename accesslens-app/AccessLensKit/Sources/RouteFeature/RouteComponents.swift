import DesignSystem
import Domain
import SwiftUI

// Small building blocks of the route screens. Only committed DesignSystem names are used (Color.al, ColorToken,
// Spacing, Radius, HitArea, alCard, FixtureLabel); button styles are local so this module does not depend on
// in-progress DesignSystem components.

/// Full-width primary / secondary button, ≥ 44 pt, Dynamic Type friendly.
struct RouteButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .frame(maxWidth: kind == .quiet ? nil : .infinity, minHeight: HitArea.minimum)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.xxs)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: Radius.card / 1.6))
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: Radius.card / 1.6).strokeBorder(Color.al.border, lineWidth: 1)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Rectangle())
    }

    private var foreground: Color {
        switch kind {
        case .primary: Color.al.onBrand
        case .secondary, .quiet: Color.al.ink
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Color.al.brand
        case .secondary: Color.al.surface
        case .quiet: .clear
        }
    }
}

extension ButtonStyle where Self == RouteButtonStyle {
    static var routePrimary: RouteButtonStyle { RouteButtonStyle(kind: .primary) }
    static var routeSecondary: RouteButtonStyle { RouteButtonStyle(kind: .secondary) }
    static var routeQuiet: RouteButtonStyle { RouteButtonStyle(kind: .quiet) }
}

extension AssessmentRowStyle {
    var token: ColorToken {
        switch self {
        case .verified: .statusMeets
        case .notVerified: .statusCannotConfirm
        case .mismatch: .statusBarrier
        case .note: .statusGaps
        }
    }
}

extension RouteTone {
    var token: ColorToken {
        switch self {
        case .verified: .statusMeets
        case .unknowns: .statusGaps
        case .blocked: .statusBarrier
        case .neutral: .statusNoData
        }
    }
}

/// "✓ Verified · Clear width 90 cm — enough for your 80 cm" with symbol + text (never colour alone).
struct AssessmentRowView: View {
    let item: AssessmentDisplay

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: item.style.symbol)
                .foregroundStyle(item.style.token.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(attributed)
                    .font(.subheadline)
                    .foregroundStyle(Color.al.ink)
                if let secondary = item.secondary {
                    Text(secondary)
                        .font(.footnote)
                        .foregroundStyle(Color.al.inkSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.accessibilityLabel)
    }

    /// "Verified · Clear width 90 cm …" with the state label in semibold.
    private var attributed: AttributedString {
        var label = AttributedString(item.style.label)
        label.inlinePresentationIntent = .stronglyEmphasized
        return label + AttributedString(" · " + item.text)
    }
}

/// One stop: number, name, floor, how you get there, its assessments and "View photo".
struct StepRowView: View {
    let step: StepDisplay
    var isLast = false
    var openTourStop: ((UUID, UUID) -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            VStack(spacing: 0) {
                Image(systemName: RouteText.modeSymbol(step.mode))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                    .frame(width: 32, height: 32)
                    .background(Color.al.canvas, in: Circle())
                    .overlay(Circle().strokeBorder(Color.al.border.opacity(0.6), lineWidth: 1))
                if !isLast {
                    Rectangle().fill(Color.al.border.opacity(0.5)).frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(RouteText.stepNumber(step.position))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.al.inkSecondary)
                Text(step.instruction)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                if let floor = step.floorLabel {
                    Text(RouteText.floor(floor))
                        .font(.subheadline)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                if let mode = step.mode {
                    Text(RouteText.modeLabel(mode))
                        .font(.footnote)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                ForEach(step.assessments) { AssessmentRowView(item: $0) }
                if let stop = step.tourStop, let openTourStop {
                    Button {
                        openTourStop(stop.tourID, stop.nodeID)
                    } label: {
                        Label(RouteText.viewPhoto, systemImage: "photo")
                    }
                    .buttonStyle(.routeQuiet)
                    .accessibilityHint(Text(step.name))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, isLast ? 0 : Spacing.s)
            Spacer(minLength: 0)
        }
    }
}

/// "Test report" — mandatory on every test report.
struct TestReportLabel: View {
    var body: some View {
        Text(RouteText.testReport)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.al.onAccent)
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, Spacing.xxs)
            .background(Color.al.accent, in: Capsule())
            .accessibilityLabel(RouteText.testReportAccessibility)
    }
}

/// Report state with symbol and text, e.g. "Needs recheck — status unknown".
struct ReportStateBadge: View {
    let state: BarrierReportState

    var body: some View {
        Label(RoutePresentation.stateText(state), systemImage: RoutePresentation.stateSymbol(state))
            .font(.caption.weight(.semibold))
            .foregroundStyle(token.color)
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, Spacing.xxs)
            .overlay(Capsule().strokeBorder(token.color, lineWidth: 1))
    }

    private var token: ColorToken {
        switch state {
        case .confirmed: .statusBarrier
        case .reported: .statusGaps
        case .stale, .unknown: .statusCannotConfirm
        case .resolved: .statusMeets
        case .rejected: .statusNoData
        }
    }
}

/// "Schematic — not to scale" tag: the graph has no real geometry.
struct SchematicTag: View {
    var body: some View {
        Label(RouteText.schematic, systemImage: "point.3.connected.trianglepath.dotted")
            .font(.caption)
            .foregroundStyle(Color.al.inkSecondary)
    }
}

/// Section heading used across the route screens.
struct RouteSectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Color.al.ink)
            .accessibilityAddTraits(.isHeader)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Searchable, floor-grouped checkpoint list (a schematic list — never a map).
struct CheckpointPickerView: View {
    let graph: IndoorGraph
    let title: String
    let selectedID: UUID?
    let onPick: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    SchematicTag()
                }
                let groups = filteredGroups
                if groups.isEmpty {
                    Text(RouteText.noMatches).foregroundStyle(Color.al.inkSecondary)
                }
                ForEach(groups) { group in
                    Section(group.label ?? (group.level == nil ? RouteText.noFloor : "\(group.level!)")) {
                        ForEach(group.nodes) { node in
                            Button {
                                onPick(node.id)
                                dismiss()
                            } label: {
                                row(node)
                            }
                            .accessibilityAddTraits(node.id == selectedID ? .isSelected : [])
                            .accessibilityIdentifier("checkpoint-\(node.id.uuidString.lowercased())")
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: Text(RouteText.searchCheckpoints))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(RouteText.cancel) { dismiss() } }
            }
        }
    }

    private var filteredGroups: [IndoorFloorGroup] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return graph.floorGroups.compactMap { group in
            guard !q.isEmpty else { return group }
            var g = group
            g.nodes = group.nodes.filter { $0.name.localizedStandardContains(q) }
            return g.nodes.isEmpty ? nil : g
        }
    }

    private func row(_ node: IndoorNode) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(node.name).foregroundStyle(Color.al.ink)
                if node.isPrimaryEntrance {
                    Text(RouteText.primaryEntrance).font(.footnote).foregroundStyle(Color.al.inkSecondary)
                }
            }
            Spacer(minLength: 0)
            if node.id == selectedID {
                Image(systemName: "checkmark")
                    .foregroundStyle(Color.al.ink)
                    .accessibilityLabel(RouteText.selected)
            }
        }
        .frame(minHeight: HitArea.minimum)
        .contentShape(Rectangle())
    }
}

extension Date {
    /// Locale-aware date and time, e.g. "28 Nov 2026, 10:05".
    var routeTimestamp: String { formatted(date: .abbreviated, time: .shortened) }
}
