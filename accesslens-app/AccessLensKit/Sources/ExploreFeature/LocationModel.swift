import CoreLocation
import Domain
import Observation

/// When-In-Use location for Explore (04 §5.1: "To show places near you"; approximate is fine).
/// Denied or restricted → Explore stays on the campus default and shows a banner with a Settings link.
@MainActor
@Observable
final class LocationModel: NSObject, CLLocationManagerDelegate {
    enum Access: Equatable { case notDetermined, allowed, off }

    private(set) var access: Access = .notDetermined
    private(set) var coordinate: Coordinate?
    @ObservationIgnored private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        update(status: manager.authorizationStatus)
    }

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    private func update(status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: access = .notDetermined
        case .authorizedAlways, .authorizedWhenInUse: access = .allowed
        default: access = .off
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.update(status: status)
            if self.access == .allowed { self.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let coordinate = Coordinate(lat: last.coordinate.latitude, lon: last.coordinate.longitude)
        Task { @MainActor in self.coordinate = coordinate }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        // Location stays unknown; Explore keeps working on the campus default.
    }
}
