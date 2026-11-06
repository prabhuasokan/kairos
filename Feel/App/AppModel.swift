import Foundation
import Observation
import CoreLocation
import WeatherKit

@MainActor
@Observable
final class AppModel {
    private(set) var forecast: Forecast?
    /// Apple Weather mark + legal link; present only when the forecast is live.
    private(set) var attribution: WeatherAttribution?
    private(set) var readings: [FeelReading] = []
    var selectedIndex = 0
    private(set) var lastLoaded: Date?

    private let location = LocationProvider()
    private let live: ForecastProvider = WeatherKitProvider()
    private let sample: ForecastProvider = SampleProvider()

    /// How each hour feels, in words. Computed once per load so scrubbing is instant.
    private(set) var felt: [FeltWeather] = []

    /// °F or °C (and mph or km/h). Remembered across launches.
    var units: FeltUnits = FeltUnits(rawValue: UserDefaults.standard.string(forKey: "units") ?? "")
        ?? .deviceDefault {
        didSet {
            UserDefaults.standard.set(units.rawValue, forKey: "units")
            describeHours()
        }
    }

    func toggleUnits() { units = units == .imperial ? .metric : .imperial }

    private func describeHours() {
        guard let f = forecast else { felt = []; return }
        felt = f.hours.indices.map {
            FeltEngine.describe(hours: f.hours, at: $0, latitude: f.latitude, longitude: f.longitude, units: units)
        }
    }

    var selectedHour: HourSample? { forecast?.hours[safe: selectedIndex] }
    var selectedReading: FeelReading? { readings[safe: selectedIndex] }
    var selectedFelt: FeltWeather? { felt[safe: selectedIndex] }

    func refreshIfStale() async {
        if let last = lastLoaded, Date().timeIntervalSince(last) < 15 * 60 { return }
        await load()
    }

    func load() async {
        let loc = await location.current()
        async let name = location.placeName(for: loc)

        var hours: [HourSample]
        var isSample = false
        do {
            hours = try await live.hours(at: loc)
            if hours.isEmpty { throw CancellationError() }
        } catch {
            // Shown in Xcode's console; tells us why live weather wasn't available.
            print("Kairos: live forecast unavailable, using sample data. \(error)")
            hours = (try? await sample.hours(at: loc)) ?? []
            isSample = true
        }

        attribution = isSample ? nil : await WeatherKitProvider.attribution()

        let f = Forecast(place: await name, latitude: loc.coordinate.latitude,
                         longitude: loc.coordinate.longitude, hours: hours, isSample: isSample)
        forecast = f
        readings = hours.map { FeelCalculator.reading(for: $0, latitude: f.latitude, longitude: f.longitude) }
        describeHours()
        selectedIndex = min(selectedIndex, max(0, hours.count - 1))
        lastLoaded = Date()
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
