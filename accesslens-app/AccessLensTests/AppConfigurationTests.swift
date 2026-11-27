import Domain
import Foundation
import Testing
@testable import AccessLens
@testable import APIClient

@Suite("App configuration")
struct AppConfigurationTests {
    @Test("Debug values from Info.plist are parsed")
    func parsesDebug() {
        let config = AppConfiguration(infoDictionary: [
            "ALAPIBaseURL": "http://localhost:3310", "ALBuildChannel": "DEBUG",
            "ALAPIEndpointKind": "local", "ALExploreDefaultBBox": "28.97,41.0,29.01,41.03",
        ])
        #expect(config.apiBaseURL?.absoluteString == "http://localhost:3310")
        #expect(config.channel == .debug)
        #expect(config.badgeTitle == "DEBUG · local")
        #expect(config.badgeHost == "localhost")
        #expect(config.exploreArea == BoundingBox(minLon: 28.97, minLat: 41.0, maxLon: 29.01, maxLat: 41.03))
    }

    @Test("Unreplaced Demo placeholder and garbage are rejected", arguments: [
        "https://set-tunnel-url-in-Demo.local.xcconfig.invalid", "", "ftp://example.com", "not a url",
    ])
    func rejectsPlaceholder(_ raw: String) {
        let config = AppConfiguration(infoDictionary: ["ALAPIBaseURL": raw, "ALBuildChannel": "DEMO", "ALAPIEndpointKind": "tunnel"])
        #expect(config.apiBaseURL == nil)
        #expect(config.badgeHost == nil)
        #expect(config.badgeTitle == "DEMO · tunnel")
    }

    @Test("Bundled Info.plist carries the build-configuration values")
    func bundled() {
        let config = AppConfiguration.current
        #expect(config.channel == .debug)
        #expect(config.apiBaseURL != nil)
        #expect(config.apiBaseURL?.absoluteString == "http://127.0.0.1:3310")
        #expect(config.exploreArea == BoundingBox(minLon: 25.6, minLat: 35.8, maxLon: 44.9, maxLat: 42.2))
    }
}

@Suite("Keychain token store", .serialized)
struct KeychainTokenStoreTests {
    @Test("Round-trips, overwrites and clears tokens in the Keychain")
    func roundTrip() throws {
        let store = KeychainTokenStore(service: "org.iaustartupsociety.accesslens.tests.\(UUID().uuidString)")
        defer { try? store.clear() }
        #expect(try store.load() == nil)
        let first = TokenPair(accessToken: "a1", accessTokenExpiresAt: Date(timeIntervalSince1970: 1_800_000_000), refreshToken: "r1")
        try store.save(first)
        #expect(try store.load() == first)
        let second = TokenPair(accessToken: "a2", accessTokenExpiresAt: Date(timeIntervalSince1970: 1_800_000_900), refreshToken: "r2")
        try store.save(second)
        #expect(try store.load() == second)
        try store.clear()
        #expect(try store.load() == nil)
    }
}
