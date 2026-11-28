import APIClient
import ProfileFeature
import SwiftUI

@main
struct AccessLensApp: App {
    @State private var dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup {
            RootTabView(configuration: dependencies.configuration, dataSource: dependencies.dataSource)
                .fixtureTourLauncher()
                .environment(\.toursService, dependencies.toursService)
                .environment(\.lensService, dependencies.lensService)
                .environment(\.captureService, dependencies.captureService)
                .environment(\.observationFactsService, dependencies.observationFactsService)
                .environment(\.connectionsService, dependencies.connectionsService)
                .environment(\.checkpointChainService, dependencies.checkpointChainService)
                .environment(\.indoorService, dependencies.indoorService)
                .environment(\.placesService, dependencies.placesService)
                .environment(\.authService, dependencies.authService)
                .environment(dependencies.profiles)
                .environment(\.suitabilityService, dependencies.suitabilityService)
                .environment(\.activeProfile, dependencies.profiles)
                // First launch creates a guest session silently (phase-01 §5); failures surface in Explore.
                .task { _ = try? await dependencies.authService.ensureSession() }
        }
    }
}
