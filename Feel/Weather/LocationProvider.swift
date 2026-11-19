import Foundation
import CoreLocation
import MapKit

/// One-shot "where am I" with a sane fallback. Location never leaves the device
/// except as the coordinate passed to the forecast request.
@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    /// Only when there has never been a fix on this phone (and location is off or failing).
    static let fallback = CLLocation(latitude: 40.6782, longitude: -73.9442) // Brooklyn

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Never>?
    /// Called when a real fix arrives after we had to answer with a stand-in, so the screen can
    /// move to where you actually are.
    var onLateFix: ((CLLocation) -> Void)?
    private var answeredWithStandIn = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// The best guess when a fresh fix is slow: iOS's own last fix, then the last one we saw,
    /// and Brooklyn only if this phone has never had one.
    private var standIn: CLLocation {
        if let cached = manager.location { return cached }
        let d = UserDefaults.standard
        if d.object(forKey: "lastLat") != nil {
            return CLLocation(latitude: d.double(forKey: "lastLat"), longitude: d.double(forKey: "lastLon"))
        }
        return Self.fallback
    }

    private func remember(_ loc: CLLocation) {
        UserDefaults.standard.set(loc.coordinate.latitude, forKey: "lastLat")
        UserDefaults.standard.set(loc.coordinate.longitude, forKey: "lastLon")
    }

    func current() async -> CLLocation {
        switch manager.authorizationStatus {
        case .denied, .restricted: return standIn
        default: break
        }
        // A fix from the last few minutes is as good as a new one, and instant.
        if let cached = manager.location, -cached.timestamp.timeIntervalSinceNow < 5 * 60 {
            remember(cached)
            return cached
        }
        return await withCheckedContinuation { cont in
            continuation = cont
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
            // Don't hang the UI on a slow fix: answer with the best guess, and correct it when
            // the real fix lands.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(6))
                guard let self, self.continuation != nil else { return }
                self.answeredWithStandIn = true
                self.finish(self.standIn)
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
            case .denied, .restricted: self.finish(self.standIn)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.remember(loc)
            if self.continuation != nil {
                self.finish(loc)
            } else if self.answeredWithStandIn {
                self.answeredWithStandIn = false
                self.onLateFix?(loc)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(self.standIn) }
    }
}
