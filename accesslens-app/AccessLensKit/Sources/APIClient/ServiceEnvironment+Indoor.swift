import Domain
import SwiftUI

/// Indoor graph / route / report service in the SwiftUI environment. Default is the labelled fixture fake (only the
/// FX-01 demo building has a graph) so previews work; the app target injects the live one.
extension EnvironmentValues {
    @Entry public var indoorService: any IndoorService = FakeIndoorService()
}
