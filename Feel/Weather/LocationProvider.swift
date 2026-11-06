import Foundation
import CoreLocation
import MapKit

/// One-shot "where am I" with a sane fallback. Location never leaves the device
/// except as the coordinate passed to the forecast request.
@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    static let fallback = CLLocation(latitude: 40.6782, longitude: -73.9442) // Brooklyn

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func current() async -> CLLocation {
        switch manager.authorizationStatus {
        case .denied, .restricted: return Self.fallback
        default: break
        }
        return await withCheckedContinuation { cont in
            continuation = cont
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
            // Don't hang the UI on a slow fix.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(6))
                self?.finish(Self.fallback)
            }
        }
    }

    /// The place's name and its own time zone (so a phone set to New York time still shows
    /// San Diego's hours correctly when you're in San Diego).
    func placeAndTimeZone(for location: CLLocation) async -> (name: String, timeZone: TimeZone) {
        guard let request = MKReverseGeocodingRequest(location: location),
              let item = try? await request.mapItems.first else { return ("Here", .current) }
        return (item.addressRepresentations?.cityName ?? item.name ?? "Here", item.timeZone ?? .current)
    }

    private func finish(_ loc: CLLocation) {
        continuation?.resume(returning: loc)
        continuation = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: self.manager.requestLocation()
            case .denied, .restricted: self.finish(Self.fallback)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in self.finish(loc) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(Self.fallback) }
    }
}
