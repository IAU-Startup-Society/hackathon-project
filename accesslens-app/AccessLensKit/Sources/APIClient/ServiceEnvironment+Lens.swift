import Domain
import SwiftUI

/// Lens and capture services in the SwiftUI environment (05 §3.2). Defaults are the labelled fixture fakes so
/// previews work; the app target always injects its own instances.
extension EnvironmentValues {
    @Entry public var lensService: any LensService = FakeLensService()
    @Entry public var captureService: any CaptureService = FakeCaptureService()
}
