import CoreLocation
import Domain
import Foundation

public enum LocationResult: Equatable, Sendable {
    case fix(LocationFix)
    /// Permission denied or restricted: let the contributor pick the spot on a map.
    case denied
    /// No fix in time (indoors, Simulator without a location).
    case unavailable
}

/// One location fix for "nearby places" and the new place's pin (When-In-Use only; 10 §4: optional, approximate is
/// acceptable). The fix is not sent with keyframes (the server does not store device location).
@MainActor
public protocol LocationProviding: AnyObject {
    func currentFix() async -> LocationResult
}

@MainActor
public final class CoreLocationProvider: NSObject, LocationProviding, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var authContinuation: CheckedContinuation<Void, Never>?
    private var fixContinuation: CheckedContinuation<LocationResult, Never>?
    private let timeout: Duration
    private var requestID = 0

    public init(timeout: Duration = .seconds(12)) {
        self.timeout = timeout
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    public func currentFix() async -> LocationResult {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authContinuation = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        switch manager.authorizationStatus {
        case .denied, .restricted: return .denied
        case .notDetermined: return .unavailable
        default: break
        }
        if let pending = fixContinuation {
            fixContinuation = nil
            pending.resume(returning: .unavailable)
        }
        requestID += 1
        let id = requestID
        return await withCheckedContinuation { continuation in
            fixContinuation = continuation
            manager.requestLocation()
            let timeout = timeout
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                guard let self, self.requestID == id else { return }
                self.finish(.unavailable)
            }
        }
    }

    private func finish(_ result: LocationResult) {
        guard let continuation = fixContinuation else { return }
        fixContinuation = nil
        continuation.resume(returning: result)
    }

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard status != .notDetermined, let c = self.authContinuation else { return }
            self.authContinuation = nil
            c.resume()
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let best = locations.min(by: { $0.horizontalAccuracy < $1.horizontalAccuracy }), best.horizontalAccuracy >= 0 else { return }
        let fix = LocationFix(coordinate: Coordinate(lat: best.coordinate.latitude, lon: best.coordinate.longitude), accuracyM: best.horizontalAccuracy)
        Task { @MainActor in self.finish(.fix(fix)) }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in self.finish(denied ? .denied : .unavailable) }
    }
}

/// Fixed answer for tests and previews.
@MainActor
public final class FakeLocationProvider: LocationProviding {
    public var result: LocationResult
    public init(_ result: LocationResult) { self.result = result }
    public func currentFix() async -> LocationResult { result }
}
