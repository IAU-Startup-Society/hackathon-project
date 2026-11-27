import Domain
import SwiftUI

/// Tours service in the SwiftUI environment (05 §3.2). The default is the labelled fixture fake so previews work;
/// the app target always injects its own instance.
extension EnvironmentValues {
    @Entry public var toursService: any ToursService = FakeToursService()
}
