import Foundation

/// Read access to the active needs profile for features that cannot import ProfileFeature (Explore, PlaceFeature).
/// ProfileFeature's `ProfilesModel` conforms; it is `@Observable`, so SwiftUI views reading `activeProfile`
/// through this protocol update when the user switches profiles.
@MainActor
public protocol ActiveProfileProvider: AnyObject {
    /// The active profile, or nil when the user has not set one up (Explore then shows no personal result).
    var activeProfile: StoredProfile? { get }
}

extension ActiveProfileProvider {
    /// The request body for suitability calls, or nil when no profile is active.
    public var activeProfileBody: NeedsProfileBody? { activeProfile?.body }
}

/// Provider with no profile: the default for previews and before the app injects its own.
@MainActor
public final class NoActiveProfile: ActiveProfileProvider {
    public nonisolated init() {}
    public var activeProfile: StoredProfile? { nil }
}
