import Domain
import Foundation

/// Typed build configuration read from Info.plist, which gets the values from the xcconfig of the
/// active build configuration (Debug / Demo / Release — 05 §6). No code change is needed to switch endpoints.
struct AppConfiguration: Equatable, Sendable {
    enum Channel: String, Sendable { case debug = "DEBUG", demo = "DEMO", release = "RELEASE" }

    let channel: Channel
    /// `local`, `tunnel` or `cloud`, shown in the build badge.
    let endpointKind: String
    /// Nil when the configured value is not a usable http(s) URL (e.g. the Demo placeholder was not replaced).
    let apiBaseURL: URL?
    let rawAPIBaseURL: String
    let exploreArea: BoundingBox

    /// Türkiye; used only if the Info.plist value is missing or malformed. TODO(Phase 03): map viewport.
    static let fallbackExploreArea = BoundingBox(minLon: 25.6, minLat: 35.8, maxLon: 44.9, maxLat: 42.2)

    init(infoDictionary: [String: Any]) {
        let rawURL = (infoDictionary["ALAPIBaseURL"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        self.rawAPIBaseURL = rawURL
        self.apiBaseURL = Self.validatedURL(rawURL)
        self.channel = Channel(rawValue: infoDictionary["ALBuildChannel"] as? String ?? "") ?? .debug
        self.endpointKind = infoDictionary["ALAPIEndpointKind"] as? String ?? "unknown"
        self.exploreArea = (infoDictionary["ALExploreDefaultBBox"] as? String).flatMap(BoundingBox.init(queryValue:))
            ?? Self.fallbackExploreArea
    }

    static func validatedURL(_ raw: String) -> URL? {
        guard let components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty, !host.hasSuffix(".invalid")
        else { return nil }
        return components.url
    }

    static let current = AppConfiguration(infoDictionary: Bundle.main.infoDictionary ?? [:])

    /// "DEMO · tunnel" — visible in Me so nobody has to guess on stage which backend is used.
    var badgeTitle: String { "\(channel.rawValue) · \(endpointKind)" }
    var badgeHost: String? { apiBaseURL?.host() }
}
