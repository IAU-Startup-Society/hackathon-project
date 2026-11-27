import Domain
import SwiftUI

/// Measurement/verification and connection services in the SwiftUI environment (05 §3.2). Defaults are the
/// in-memory fakes (as a guest) so previews work; the app target always injects its own instances.
extension EnvironmentValues {
    @Entry public var observationFactsService: any ObservationFactsService = FakeObservationFactsService()
    @Entry public var connectionsService: any ConnectionsService = FakeConnectionsService(role: .viewer)
}
