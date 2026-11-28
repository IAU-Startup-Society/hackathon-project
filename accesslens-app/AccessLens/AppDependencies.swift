import APIClient
import Domain
import Foundation
import ProfileFeature

/// Composition root: builds the services the features receive through the SwiftUI environment.
@MainActor
final class AppDependencies {
    enum DataSource: Equatable { case live, fixtures }

    let configuration: AppConfiguration
    let placesService: any PlacesService
    let authService: any AuthService
    let toursService: any ToursService
    let suitabilityService: any SuitabilityService
    let lensService: any LensService
    let captureService: any CaptureService
    let observationFactsService: any ObservationFactsService
    let connectionsService: any ConnectionsService
    let checkpointChainService: any CheckpointChainService
    /// Indoor graph, routes and barrier reports (AccessPath).
    let indoorService: any IndoorService
    let dataSource: DataSource
    /// Needs profiles, on this phone only (ADR-014).
    let profiles: ProfilesModel

    init(configuration: AppConfiguration = .current) {
        self.configuration = configuration
        profiles = ProfilesModel(store: Self.makeProfileStore())
        let tokenStore = KeychainTokenStore(service: (Bundle.main.bundleIdentifier ?? "accesslens") + ".session")
        if !Self.forceFixtures,
           let url = configuration.apiBaseURL,
           let live = LiveServices.makeServices(
               environment: APIEnvironment(baseURL: url),
               tokenStore: tokenStore,
               clientLabel: "ios-\(configuration.channel.rawValue.lowercased())"
           ) {
            placesService = live.places
            authService = live.auth
            toursService = LiveServices.makeToursService(environment: APIEnvironment(baseURL: url), sharingClientOf: live.places)
                ?? FakeToursService()
            suitabilityService = LiveServices.makeSuitabilityService(sharingClientOf: live.places) ?? FakeSuitabilityService()
            let lens = LiveServices.makeLensServices(environment: APIEnvironment(baseURL: url), sharingSessionOf: live.auth)
            lensService = lens?.lens ?? FakeLensService()
            captureService = lens?.capture ?? FakeCaptureService()
            let facts = LiveServices.makeObservationFactsServices(environment: APIEnvironment(baseURL: url), sharingSessionOf: live.auth)
            observationFactsService = facts?.facts ?? FakeObservationFactsService()
            connectionsService = facts?.connections ?? FakeConnectionsService(role: .viewer)
            checkpointChainService = LiveServices.makeCheckpointChainService(environment: APIEnvironment(baseURL: url), sharingSessionOf: live.auth)
                ?? FakeCheckpointChainService()
            indoorService = LiveServices.makeIndoorService(environment: APIEnvironment(baseURL: url), sharingSessionOf: live.auth)
                ?? FakeIndoorService()
            dataSource = .live
        } else {
            // No usable API URL (e.g. the Demo tunnel URL is not set) or UI tests: labelled demo fixtures.
            placesService = FakePlacesService()
            authService = FakeAuthService()
            toursService = FakeToursService()
            suitabilityService = FakeSuitabilityService()
            lensService = FakeLensService()
            captureService = FakeCaptureService()
            observationFactsService = FakeObservationFactsService()
            connectionsService = FakeConnectionsService(role: .viewer)
            checkpointChainService = FakeCheckpointChainService()
            indoorService = FakeIndoorService()
            dataSource = .fixtures
        }
    }

    /// Profiles file under Application Support; UI tests pass `-ALInMemoryProfiles YES` (Debug only) to start empty,
    /// or `-ALSeedProfiles YES` for two sample profiles.
    private static func makeProfileStore() -> any ProfileStore {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "ALSeedProfiles") {
            // UI tests: two labelled sample profiles, "Me" (manual wheelchair) active and "Dad" (walker).
            let me = StoredProfile(name: "Me", body: ProfileTemplate.template(.manualWheelchair).makeBody())
            let dad = StoredProfile(name: "Dad", body: ProfileTemplate.template(.walkerRollator).makeBody())
            return InMemoryProfileStore(profiles: [me, dad], activeProfileID: me.id)
        }
        if UserDefaults.standard.bool(forKey: "ALInMemoryProfiles") { return InMemoryProfileStore() }
        #endif
        guard let url = try? FileProfileStore.defaultFileURL() else { return InMemoryProfileStore() }
        return FileProfileStore(fileURL: url)
    }

    /// UI tests pass `-ALUseFixtureServices YES` to run without a backend. Honoured in Debug builds only.
    private static var forceFixtures: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "ALUseFixtureServices")
        #else
        false
        #endif
    }
}
