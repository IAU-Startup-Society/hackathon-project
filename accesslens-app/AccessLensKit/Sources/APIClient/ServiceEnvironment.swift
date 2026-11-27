import Domain
import SwiftUI

/// Services are passed through the SwiftUI environment as protocol types (05 §3.2).
/// Defaults are labelled fixture fakes so previews work; the app target always injects its own instances.
extension EnvironmentValues {
    @Entry public var placesService: any PlacesService = FakePlacesService()
    @Entry public var authService: any AuthService = FakeAuthService()
}
