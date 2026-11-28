import DesignSystem
import Domain
import SwiftUI

/// Manual step-by-step navigation (P0, no AR): choose where you are (default = route start), then confirm each
/// checkpoint with "I'm at …". Instructions come only from the link mode and checkpoint names.
struct RouteNavigationView: View {
    @Bindable var model: RouteFlowModel
    let openTourStop: ((UUID, UUID) -> Void)?
    /// False only for snapshot rendering (`ImageRenderer` cannot draw a `ScrollView`).
    var scrolls = true
    @Environment(\.activeProfile) private var activeProfile
    @Environment(\.dismiss) private var dismiss
    @AppStorage("al.route.haptics") private var hapticsEnabled = true
    @State private var navigation = RouteNavigation(steps: [])
    @State private var locateChoice: UUID?
    @State private var showGraphPicker = false
    @State private var offRouteID: UUID?
    @State private var reportTarget: ReportFormTarget?

    init(model: RouteFlowModel, openTourStop: ((UUID, UUID) -> Void)?, scrolls: Bool = true) {
        self.model = model
        self.openTourStop = openTourStop
        self.scrolls = scrolls
        let navigation = RouteNavigation(steps: model.instructionSteps)
        _navigation = State(initialValue: navigation)
        _locateChoice = State(initialValue: navigation.defaultStartID)
    }

    var page: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            InlineNoticeCompat(text: RouteText.arUnavailable, systemImage: "arkit")
            if model.conditionsChanged {
                Button { Task { await replanSame() } } label: { Label(RouteText.conditionsChanged, systemImage: "arrow.clockwise") }
                    .buttonStyle(.routePrimary)
            }
            switch navigation.phase {
            case .locating: locating
            case .guiding: guiding
            case .arrived: arrived
            }
            Text(RouteText.disclaimer)
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.m)
    }

    var body: some View {
        Group {
            if scrolls { ScrollView { page } } else { page }
        }
        .background(Color.al.canvas)
        .navigationTitle(RouteText.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if navigation.phase == .guiding {
                ToolbarItem(placement: .primaryAction) {
                    Button(navigation.isPaused ? RouteText.resume : RouteText.pause) {
                        if navigation.isPaused { navigation.resume() } else { navigation.pause() }
                    }
                    .accessibilityIdentifier("pauseResume")
                }
            }
        }
        .sensoryFeedback(trigger: navigation.index) { _, _ in hapticsEnabled ? .success : nil }
        .task { await model.pollReports() }
        .onAppear { resetNavigationIfNeeded() }
        .sheet(isPresented: $showGraphPicker) {
            if let graph = model.graph {
                CheckpointPickerView(graph: graph, title: RouteText.whereAreYou, selectedID: locateChoice) { id in
                    choose(id)
                }
            }
        }
        .sheet(item: $reportTarget) { target in
            ReportFormView(model: model, initialTarget: target.target)
        }
    }

    private func resetNavigationIfNeeded() {
        let steps = model.instructionSteps
        if navigation.steps != steps {
            navigation = RouteNavigation(steps: steps)
            locateChoice = navigation.defaultStartID
        }
    }

    // MARK: Locating

    private var locating: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            RouteSectionTitle(text: RouteText.whereAreYou)
            Text(RouteText.whereAreYouHint).font(.subheadline).foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(navigation.steps) { step in
                Button { locateChoice = step.checkpointID; offRouteID = nil } label: {
                    HStack(spacing: Spacing.s) {
                        Image(systemName: locateChoice == step.checkpointID ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(Color.al.ink)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.name).foregroundStyle(Color.al.ink)
                            if let floor = step.floorLabel {
                                Text(RouteText.floor(floor)).font(.footnote).foregroundStyle(Color.al.inkSecondary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: HitArea.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(locateChoice == step.checkpointID ? .isSelected : [])
            }
            Button(RouteText.somewhereElse) { showGraphPicker = true }
                .buttonStyle(.routeQuiet)
            if let offRouteID, let node = model.node(offRouteID) {
                Text(RouteText.offRoute(node.name)).font(.subheadline).foregroundStyle(Color.al.ink)
                Button(RouteText.replanFromHere) {
                    Task {
                        if await model.replan(from: offRouteID, profile: activeProfile.activeProfile) {
                            navigation = RouteNavigation(steps: model.instructionSteps)
                            if !model.instructionSteps.isEmpty { navigation.begin(at: offRouteID) } else { dismiss() }
                            self.offRouteID = nil
                        }
                    }
                }
                .buttonStyle(.routeSecondary)
            } else {
                Button(RouteText.beginHere) {
                    if let id = locateChoice { choose(id) }
                }
                .buttonStyle(.routePrimary)
                .disabled(locateChoice == nil)
                .accessibilityIdentifier("beginNavigation")
            }
        }
        .alCard()
    }

    private func choose(_ id: UUID) {
        locateChoice = id
        if navigation.begin(at: id) {
            offRouteID = nil
        } else {
            offRouteID = id
        }
    }

    // MARK: Guiding

    @ViewBuilder
    private var guiding: some View {
        if let current = navigation.current {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(RouteText.stepOf(navigation.index + 1, navigation.steps.count))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.al.inkSecondary)
                Text(RouteText.youAreAt(current.name))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.al.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("navCurrent")
                if let floor = current.floorLabel {
                    Text(RouteText.floor(floor)).font(.subheadline).foregroundStyle(Color.al.inkSecondary)
                }
                if let next = navigation.next {
                    Text(RouteText.nextInstruction(next.instruction))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.al.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("navNext")
                    ForEach(next.assessments) { AssessmentRowView(item: $0) }
                    if let stop = next.tourStop, let openTourStop {
                        Button { openTourStop(stop.tourID, stop.nodeID) } label: { Label(RouteText.viewPhoto, systemImage: "photo") }
                            .buttonStyle(.routeQuiet)
                    }
                }
                if navigation.isPaused {
                    Text(RouteText.paused).font(.subheadline).foregroundStyle(Color.al.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .alCard()
            VStack(spacing: Spacing.s) {
                if let next = navigation.next {
                    Button {
                        if navigation.advance() {
                            AccessibilityNotification.Announcement(RouteText.advancedTo(next.name)).post()
                        }
                    } label: {
                        Text(RouteText.imAt(next.name))
                    }
                    .buttonStyle(.routePrimary)
                    .disabled(navigation.isPaused)
                    .accessibilityIdentifier("imAtNext")
                }
                Button(RouteText.notSure) {
                    locateChoice = navigation.current?.checkpointID
                    navigation.relocate()
                }
                .buttonStyle(.routeSecondary)
                .accessibilityIdentifier("notSure")
                Button {
                    reportTarget = ReportFormTarget(target: reportTargetHere)
                } label: {
                    Label(RouteText.reportHere, systemImage: "exclamationmark.bubble")
                }
                .buttonStyle(.routeSecondary)
                Toggle(RouteText.vibrate, isOn: $hapticsEnabled)
                    .font(.subheadline)
                    .frame(minHeight: HitArea.minimum)
            }
        }
    }

    /// The connection to the next stop if there is one, else the current checkpoint.
    private var reportTargetHere: BarrierReportTarget? {
        if let connection = navigation.next?.connectionID { return .connection(connection) }
        return navigation.current.map { .checkpoint($0.checkpointID) }
    }

    // MARK: Arrived

    private var arrived: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Label {
                Text(RouteText.arrived(navigation.current?.name ?? ""))
                    .font(.title3.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "flag.checkered")
            }
            .foregroundStyle(Color.al.ink)
            .accessibilityIdentifier("navArrived")
            Button(RouteText.endNavigation) { dismiss() }
                .buttonStyle(.routePrimary)
            Button(RouteText.reportHere) {
                reportTarget = ReportFormTarget(target: navigation.current.map { .checkpoint($0.checkpointID) })
            }
            .buttonStyle(.routeSecondary)
        }
        .alCard()
    }

    private func replanSame() async {
        let at = navigation.current?.checkpointID
        if await model.replan() {
            navigation = RouteNavigation(steps: model.instructionSteps)
            if let at, navigation.begin(at: at) { return }
            locateChoice = navigation.defaultStartID
        }
    }
}

/// Information notice (icon + text, no colour-only meaning).
struct InlineNoticeCompat: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage)
        }
        .font(.subheadline)
        .foregroundStyle(Color.al.ink)
        .padding(Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card / 1.6))
        .overlay(RoundedRectangle(cornerRadius: Radius.card / 1.6).strokeBorder(Color.al.border.opacity(0.6), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
