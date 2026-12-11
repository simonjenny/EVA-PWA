import CoreLocation
import Foundation
import Observation

/// Standort (PWA: `watchPosition`, grobe Genauigkeit, `maximumAge` 60 s).
@MainActor @Observable
public final class LocationService: NSObject, CLLocationManagerDelegate {
    public enum Status: Sendable, Equatable { case pending, ok, denied }

    public private(set) var status: Status = .pending
    public private(set) var latitude: Double?
    public private(set) var longitude: Double?

    @ObservationIgnored private let manager = CLLocationManager()

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 50
    }

    public func start() {
        switch manager.authorizationStatus {
        case .denied, .restricted: status = .denied
        case .notDetermined: manager.requestWhenInUseAuthorization()
        default: manager.startUpdatingLocation()
        }
    }

    public func stop() { manager.stopUpdatingLocation() }

    /// Einmalige Standortabfrage (Watch / Widgets).
    public var coordinate: (lat: Double, lon: Double)? {
        guard let latitude, let longitude else { return nil }
        return (latitude, longitude)
    }

    // MARK: CLLocationManagerDelegate

    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            switch s {
            case .denied, .restricted: self.status = .denied; self.latitude = nil; self.longitude = nil
            case .notDetermined: break
            default: self.manager.startUpdatingLocation()
            }
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        let (lat, lon) = (c.latitude, c.longitude)
        Task { @MainActor in self.latitude = lat; self.longitude = lon; self.status = .ok }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in if denied { self.status = .denied } }
    }
}
