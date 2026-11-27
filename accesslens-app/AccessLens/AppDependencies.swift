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
    let lensService: any LensService
    let captureService: any CaptureService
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
            let lens = LiveServices.makeLensServices(environment: APIEnvironment(baseURL: url), sharingSessionOf: live.auth)
            lensService = lens?.lens ?? FakeLensService()
            captureService = lens?.capture ?? FakeCaptureService()
            dataSource = .live
        } else {
            // No usable API URL (e.g. the Demo tunnel URL is not set) or UI tests: labelled demo fixtures.
            placesService = FakePlacesService()
            authService = FakeAuthService()
            toursService = FakeToursService()
            lensService = FakeLensService()
            captureService = FakeCaptureService()
            dataSource = .fixtures
        }
    }

    /// Profiles file under Application Support; UI tests pass `-ALInMemoryProfiles YES` (Debug only) to start empty.
    private static func makeProfileStore() -> any ProfileStore {
        #if DEBUG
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
