import Domain
import SwiftUI

/// Suitability service and the active needs profile in the SwiftUI environment (05 §3.2).
/// Explore and PlaceFeature read these and never import ProfileFeature; the app target injects its `ProfilesModel`
/// as `activeProfile`. Defaults are the labelled fixture fake and "no profile" so previews work.
extension EnvironmentValues {
    @Entry public var suitabilityService: any SuitabilityService = FakeSuitabilityService()
    @Entry public var activeProfile: any ActiveProfileProvider = NoActiveProfile()
}
