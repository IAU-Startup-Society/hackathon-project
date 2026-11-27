import APIClient
import Domain
import Foundation

/// Composition root: builds the services the features receive through the SwiftUI environment.
@MainActor
final class AppDependencies {
    enum DataSource: Equatable { case live, fixtures }

    let configuration: AppConfiguration
    let placesService: any PlacesService
    let authService: any AuthService
    let toursService: any ToursService
    let dataSource: DataSource

    init(configuration: AppConfiguration = .current) {
        self.configuration = configuration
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
            dataSource = .live
        } else {
            // No usable API URL (e.g. the Demo tunnel URL is not set) or UI tests: labelled demo fixtures.
            placesService = FakePlacesService()
            authService = FakeAuthService()
            toursService = FakeToursService()
            dataSource = .fixtures
        }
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
