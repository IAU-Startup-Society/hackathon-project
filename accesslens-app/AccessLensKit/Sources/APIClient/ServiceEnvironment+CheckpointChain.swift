import Domain
import SwiftUI

/// Linear chain service in the SwiftUI environment. Default is the empty fake (nothing shown) so previews work;
/// the app target injects the live one.
extension EnvironmentValues {
    @Entry public var checkpointChainService: any CheckpointChainService = FakeCheckpointChainService()
}
