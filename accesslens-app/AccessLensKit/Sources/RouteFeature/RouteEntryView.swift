import APIClient
import DesignSystem
import Domain
import SwiftUI

/// Compact AccessPath card for the place page: coverage line, "Plan an accessible route" and "Current conditions".
/// Hidden entirely when the place has no published indoor graph (404). The route screens are pushed onto the place
/// page's navigation stack (no sheet), so the app target can present the tour viewer full screen from `openTourStop`.
public struct RouteEntryView: View {
    @Environment(\.indoorService) private var service
    private let placeID: UUID
    private let openTourStop: ((_ tourID: UUID, _ nodeID: UUID) -> Void)?
    @State private var model: RouteFlowModel?

    /// - Parameters:
    ///   - placeID: the place.
    ///   - openTourStop: shows the photo of a checkpoint (tour viewer at that stop); nil hides "View photo".
    public init(placeID: UUID, openTourStop: ((_ tourID: UUID, _ nodeID: UUID) -> Void)?) {
        self.placeID = placeID
        self.openTourStop = openTourStop
    }

    public var body: some View {
        Group {
            if let model {
                RouteEntryCard(model: model, openTourStop: openTourStop)
            }
        }
        .task(id: placeID) {
            if model?.placeID != placeID { model = RouteFlowModel(placeID: placeID, service: service) }
            await model?.load()
        }
    }
}

struct RouteEntryCard: View {
    @Bindable var model: RouteFlowModel
    let openTourStop: ((UUID, UUID) -> Void)?

    var body: some View {
        switch model.graphState {
        case .loading, .unavailable:
            EmptyView()
        case .failed(let error):
            VStack(alignment: .leading, spacing: Spacing.s) {
                RouteSectionTitle(text: RouteText.entryTitle)
                Text(RouteText.entryFailed + " " + RouteText.error(error))
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(RouteText.tryAgain) { Task { await model.load() } }
                    .buttonStyle(.routeSecondary)
            }
            .alCard()
        case .loaded(let graph):
            loaded(graph)
        }
    }

    private func loaded(_ graph: IndoorGraph) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                RouteSectionTitle(text: RouteText.entryTitle)
                Spacer(minLength: Spacing.xs)
                if graph.isFixture { FixtureLabel() }
            }
            Text(RouteText.coverage(graph.coverage))
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("routeCoverage")
            NavigationLink {
                RoutePlannerView(model: model, openTourStop: openTourStop)
            } label: {
                Label(RouteText.planRoute, systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            }
            .buttonStyle(.routePrimary)
            .disabled(!graph.isRoutable)
            .accessibilityIdentifier("planRoute")
            NavigationLink {
                ReportsView(model: model)
            } label: {
                HStack {
                    Label(RouteText.currentConditions(model.openReportCount), systemImage: "exclamationmark.bubble")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").accessibilityHidden(true)
                }
            }
            .buttonStyle(.routeSecondary)
            .accessibilityIdentifier("currentConditions")
        }
        .alCard()
        // Keep the count current while the place page is visible.
        .task { await model.pollReports() }
    }
}

#Preview("Entry — fixture") {
    NavigationStack {
        ScrollView {
            RouteEntryView(placeID: FixtureIndoor.placeID, openTourStop: { _, _ in })
                .padding()
        }
    }
}
