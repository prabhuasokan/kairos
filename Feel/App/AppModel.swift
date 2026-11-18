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

    /// The next hour, minute by minute, where you are. Nil for picked places and where Apple
    /// doesn't offer it.
    private(set) var minuteRain: MinuteRain?
    private var minutesLoaded: Date?

    /// The rain strip shows only when it has something to say: where you are, at Now, with rain
    /// somewhere in what's left of the hour it covers.
    var showsRain: Bool {
        guard placeChoice.isCurrent, selectedIndex == 0, let r = minuteRain,
              r.end.timeIntervalSinceNow > 10 * 60 else { return false }
        return r.hasRain(from: r.nowIndex())
    }

    /// Minutes go stale fast; fetch again when the sheet is opened and they're over five minutes old.
    func refreshMinutes() async {
        guard placeChoice.isCurrent, let f = forecast else { return }
        if let last = minutesLoaded, Date().timeIntervalSince(last) < 5 * 60 { return }
        await loadMinutes(at: CLLocation(latitude: f.latitude, longitude: f.longitude))
    }

    private func loadMinutes(at loc: CLLocation) async {
        var m = await WeatherKitProvider.minutes(at: loc)
        #if DEBUG
        if let demo = UserDefaults.standard.string(forKey: "demoMinutes") { m = DemoForecast.minutes(named: demo) }
        #endif
        // You may have picked another place while this was on its way.
        guard placeChoice.isCurrent else { return }
        minuteRain = m
        minutesLoaded = Date()
    }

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

    /// Wherever you are, or a painted place you picked. Remembered across launches.
    private(set) var placeChoice: PlaceChoice = .load()

    func choose(_ choice: PlaceChoice) {
        guard choice != placeChoice else { return }
        placeChoice = choice
        choice.save()
        selectedIndex = 0
        Task { await load() }
    }

    /// True when you've wandered: another place is picked, or the dial is turned off Now.
    var isAwayFromHereAndNow: Bool { !placeChoice.isCurrent || selectedIndex != 0 }

    /// Back to where you are, right now: like the recentre button on a map.
    func returnToHereAndNow() {
        selectedIndex = 0
        choose(.current)
    }

    private func describeHours() {
        guard let f = forecast else { felt = []; return }
        felt = f.hours.indices.map {
            FeltEngine.describe(hours: f.hours, at: $0, latitude: f.latitude, longitude: f.longitude,
                                timeZone: f.timeZone, units: units)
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
        let choice = placeChoice
        let loc: CLLocation
        let name: String
        let timeZone: TimeZone
        switch choice {
        case .current:
            loc = await location.current()
            let found = await location.placeAndTimeZone(for: loc)
            name = found.name
            timeZone = found.timeZone
        case .place(let p):
            loc = p.location
            name = p.name
            timeZone = p.timeZone
        }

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
        #if DEBUG
        // Filming only: `-demoForecast rainyAfternoon` stages a sticky, rainy afternoon that dries out.
        if let demo = UserDefaults.standard.string(forKey: "demoForecast"),
           let staged = DemoForecast.hours(named: demo, timeZone: timeZone) {
            hours = staged
            isSample = false
        }
        #endif

        attribution = isSample ? nil : await WeatherKitProvider.attribution()

        // A newer choice may have arrived while this one was loading; let that load win.
        guard choice == placeChoice else { return }

        let f = Forecast(place: name, latitude: loc.coordinate.latitude,
                         longitude: loc.coordinate.longitude, hours: hours, isSample: isSample,
                         timeZone: timeZone, isCurrentLocation: choice.isCurrent)
        forecast = f
        readings = hours.map { FeelCalculator.reading(for: $0, latitude: f.latitude, longitude: f.longitude) }
        describeHours()
        selectedIndex = min(selectedIndex, max(0, hours.count - 1))
        lastLoaded = Date()

        // The next hour, minute by minute, arrives on its own: the screen never waits for it.
        if choice.isCurrent {
            Task { await loadMinutes(at: loc) }
        } else {
            minuteRain = nil
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
