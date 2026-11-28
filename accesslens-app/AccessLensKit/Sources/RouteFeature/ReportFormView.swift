import DesignSystem
import Domain
import SwiftUI

/// "Report a problem": where (a checkpoint or a connection from the graph), what (category), an optional note with a
/// privacy warning, and a visible "This is a test report" toggle (on by default in Debug builds).
struct ReportFormView: View {
    let model: RouteFlowModel
    @Environment(\.dismiss) private var dismiss
    @State private var target: BarrierReportTarget?
    @State private var category: BarrierReportCategory = .temporaryObstruction
    @State private var note = ""
    @State private var isTest: Bool
    @State private var sending = false
    @State private var outcome: String?
    @State private var failure: String?

    init(model: RouteFlowModel, initialTarget: BarrierReportTarget?) {
        self.model = model
        _target = State(initialValue: initialTarget)
        _isTest = State(initialValue: ReportFormView.defaultIsTest)
    }

    static var defaultIsTest: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    var body: some View {
        NavigationStack {
            Form {
                if let outcome {
                    Section {
                        Label(outcome, systemImage: "checkmark.circle").foregroundStyle(Color.al.ink)
                        Button(RouteText.done) { dismiss() }.frame(minHeight: HitArea.minimum)
                    }
                } else {
                    whereSection
                    whatSection
                    noteSection
                    testSection
                    Section {
                        Button {
                            Task { await send() }
                        } label: {
                            if sending { HStack { ProgressView(); Text(RouteText.sending) } } else { Text(RouteText.send) }
                        }
                        .frame(minHeight: HitArea.minimum)
                        .disabled(target == nil || sending)
                        .accessibilityIdentifier("sendReport")
                        if let failure {
                            Text(failure).foregroundStyle(ColorToken.statusBarrier.color)
                        }
                    }
                }
            }
            .navigationTitle(RouteText.formTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(RouteText.cancel) { dismiss() } }
            }
        }
    }

    private var whereSection: some View {
        Section(RouteText.whereHeading) {
            Picker(RouteText.chooseTarget, selection: $target) {
                Text(RouteText.chooseTarget).tag(BarrierReportTarget?.none)
                if let graph = model.graph {
                    ForEach(graph.floorGroups) { group in
                        ForEach(group.nodes) { node in
                            Text(RouteText.checkpointTarget + ": " + node.name).tag(BarrierReportTarget?.some(.checkpoint(node.id)))
                        }
                    }
                    ForEach(graph.edges) { edge in
                        Text(RouteText.connectionTarget + ": " + connectionName(edge, graph))
                            .tag(BarrierReportTarget?.some(.connection(edge.id)))
                    }
                }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("reportTarget")
            SchematicTag()
        }
    }

    private func connectionName(_ edge: IndoorEdge, _ graph: IndoorGraph) -> String {
        RouteText.connectionName(
            graph.node(edge.fromCheckpointID)?.name ?? RouteText.unknownLocation,
            graph.node(edge.toCheckpointID)?.name ?? RouteText.unknownLocation,
            RouteText.modeLabel(edge.mode)
        )
    }

    private var whatSection: some View {
        Section(RouteText.whatHeading) {
            Picker(RouteText.whatHeading, selection: $category) {
                ForEach(BarrierReportCategory.allCases, id: \.self) { category in
                    Text(RouteText.category(category)).tag(category)
                }
            }
            .pickerStyle(.navigationLink)
        }
    }

    private var noteSection: some View {
        Section {
            TextField(RouteText.notePlaceholder, text: $note, axis: .vertical)
                .lineLimit(3...6)
                .onChange(of: note) { _, value in
                    if value.count > NewBarrierReport.noteMaxLength { note = String(value.prefix(NewBarrierReport.noteMaxLength)) }
                }
            Label(RouteText.privacyWarning, systemImage: "hand.raised")
                .font(.footnote)
                .foregroundStyle(Color.al.ink)
        } header: {
            Text(RouteText.noteHeading)
        } footer: {
            Text(RouteText.charactersLeft(NewBarrierReport.noteMaxLength - note.count))
        }
    }

    private var testSection: some View {
        Section {
            Toggle(RouteText.isTestToggle, isOn: $isTest)
                .frame(minHeight: HitArea.minimum)
                .accessibilityIdentifier("isTestToggle")
            if isTest { TestReportLabel() }
        } footer: {
            Text(RouteText.isTestHint)
        }
    }

    private func send() async {
        guard let target else { return }
        sending = true
        failure = nil
        defer { sending = false }
        do {
            let created = try await model.submit(NewBarrierReport(target: target, category: category, note: note, isTest: isTest))
            outcome = created.duplicate ? RouteText.duplicate : RouteText.sent
            if let outcome { AccessibilityNotification.Announcement(outcome).post() }
        } catch let error as DomainError {
            failure = RouteText.sendFailed + " " + RouteText.error(error)
        } catch {
            failure = RouteText.sendFailed
        }
    }
}
