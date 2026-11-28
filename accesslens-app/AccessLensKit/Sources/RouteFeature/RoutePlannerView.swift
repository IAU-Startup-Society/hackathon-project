import APIClient
import DesignSystem
import Domain
import SwiftUI

/// Pick start and destination (floor-grouped, searchable), see who the route is for, and plan.
struct RoutePlannerView: View {
    @Bindable var model: RouteFlowModel
    let openTourStop: ((UUID, UUID) -> Void)?
    /// False only for snapshot rendering (`ImageRenderer` cannot draw a `ScrollView`).
    var scrolls = true
    @Environment(\.activeProfile) private var activeProfile
    @State private var picking: Endpoint?
    @State private var showResult = false

    enum Endpoint: String, Identifiable {
        case start, destination
        var id: String { rawValue }
    }

    var page: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            if let graph = model.graph {
                if graph.isFixture { FixtureLabel() }
                SchematicTag()
                endpoints(graph)
                profileLine
                planSection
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
        .navigationTitle(RouteText.plannerTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $picking) { endpoint in
            if let graph = model.graph {
                CheckpointPickerView(
                    graph: graph,
                    title: endpoint == .start ? RouteText.chooseStart : RouteText.chooseDestination,
                    selectedID: endpoint == .start ? model.fromID : model.toID
                ) { id in
                    if endpoint == .start { model.fromID = id } else { model.toID = id }
                }
            }
        }
        .navigationDestination(isPresented: $showResult) {
            RouteResultView(model: model, openTourStop: openTourStop)
        }
    }

    private func endpoints(_ graph: IndoorGraph) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            endpointButton(.start, title: RouteText.start, node: model.node(model.fromID), placeholder: RouteText.chooseStart)
            Button {
                model.swap()
            } label: {
                Label(RouteText.swap, systemImage: "arrow.up.arrow.down")
            }
            .buttonStyle(.routeQuiet)
            .disabled(model.fromID == nil && model.toID == nil)
            endpointButton(.destination, title: RouteText.destination, node: model.node(model.toID), placeholder: RouteText.chooseDestination)
        }
        .alCard()
    }

    private func endpointButton(_ endpoint: Endpoint, title: String, node: IndoorNode?, placeholder: String) -> some View {
        Button {
            picking = endpoint
        } label: {
            HStack(spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.caption.weight(.semibold)).foregroundStyle(Color.al.inkSecondary)
                    Text(node?.name ?? placeholder)
                        .font(.body.weight(node == nil ? .regular : .semibold))
                        .foregroundStyle(node == nil ? Color.al.inkSecondary : Color.al.ink)
                    if let floor = node?.floorLabel {
                        Text(RouteText.floor(floor)).font(.footnote).foregroundStyle(Color.al.inkSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundStyle(Color.al.inkSecondary).accessibilityHidden(true)
            }
            .frame(minHeight: HitArea.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(placeholder)
        .accessibilityIdentifier("pick-\(endpoint.rawValue)")
    }

    private var profileLine: some View {
        Label {
            Text(activeProfile.activeProfile.map { RouteText.forProfile($0.name) } ?? RouteText.noProfile)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "person.crop.circle")
        }
        .font(.subheadline)
        .foregroundStyle(Color.al.ink)
    }

    @ViewBuilder
    private var planSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Button {
                Task {
                    if await model.plan(profile: activeProfile.activeProfile) { showResult = true }
                }
            } label: {
                if model.planState == .planning {
                    HStack(spacing: Spacing.xs) { ProgressView(); Text(RouteText.planning) }
                } else {
                    Text(RouteText.planButton)
                }
            }
            .buttonStyle(.routePrimary)
            .disabled(!model.canPlan)
            .accessibilityIdentifier("planButton")
            if case .failed(let error) = model.planState {
                Text(RouteText.planFailed + " " + RouteText.error(error))
                    .font(.subheadline)
                    .foregroundStyle(ColorToken.statusBarrier.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
