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

    /// The rain strip shows only when it has something to say: at Now, with rain somewhere in
    /// what's left of the hour it covers. For wherever you're looking, current location or a
    /// painted place.
    var showsRain: Bool {
        guard selectedIndex == 0, let r = minuteRain,
              r.end.timeIntervalSinceNow > 10 * 60 else { return false }
        return r.isWorthMentioning(from: r.nowIndex())
    }

    /// The lock screen's three hours: this hour minute by minute, then two more from the hourly
    /// forecast (known only to the hour, so the words say "about 1:00" there).
    var threeHourRain: MinuteRain? {
        guard var r = minuteRain, let f = forecast else { return minuteRain }
        let exact = r.count
        for m in exact..<180 {
            let d = r.date(at: m)
            guard let h = f.hours.last(where: { $0.date <= d }), d < h.date.addingTimeInterval(3600) else { break }
            r.rates.append(h.precipChance < 0.3 ? 0 : (h.precipMMPerHour * 10).rounded() / 10)
        }
        r.exact = exact
        return r
    }

    /// The reminder iOS is holding for when the rain eases or stops. Read back from iOS, so it's
    /// still shown after the app has been killed.
    private(set) var reminder: PendingReminder?

    func syncReminder() async {
        reminder = await RainReminder.pending()
    }

    func setReminder(_ turn: RainTurn, in rain: MinuteRain) async {
        if let at = await RainReminder.schedule(rain: rain, turn: turn) {
            reminder = PendingReminder(at: at, stops: turn.stops)
        }
        await RainLive.update { $0.reminderAt = self.reminder?.at; $0.reminderStops = turn.stops }
    }

    func cancelReminder() async {
        RainReminder.cancel()
        reminder = nil
        await RainLive.update { $0.reminderAt = nil }
    }

    /// A fresh forecast moves a pending reminder to the new time, so it rings when the rain
    /// actually eases or stops, not when an older forecast said it would.
    private func keepReminderCurrent() async {
        guard let p = await RainReminder.pending(), let rain = threeHourRain else { reminder = nil; return }
        let now = rain.nowIndex()
        if let t = RainStatus.turn(rain, from: now) {
            let at = rain.date(at: t.at)
            if abs(at.timeIntervalSince(p.at)) > 60 || t.stops != p.stops {
                await setReminder(t, in: rain)
                return
            }
        } else if RainStatus.level(rain.rates[now]) == 0 {
            // It has already stopped, sooner than forecast: say so now rather than later.
            await setReminder(RainTurn(at: min(now + 1, rain.count - 1), stops: true), in: rain)
            return
        }
        reminder = p
    }

    /// The lock-screen card follows the latest forecast for its place: brought up to date while rain
    /// is still coming, and taken away once it isn't, so it never sits there with old times.
    func keepLiveCurrent() async {
        guard let card = RainLive.current, card.attributes.place == forecast?.place else {
            // A card whose whole span is over goes, whatever place it was for.
            if let card = RainLive.current, card.content.state.rain.end < Date() { await RainLive.end() }
            return
        }
        guard let rain = threeHourRain, rain.isWorthMentioning(from: rain.nowIndex()) else {
            await RainLive.end()
            return
        }
        await RainLive.update { $0.rain = rain }
    }

    /// Minutes go stale fast; fetch again when the sheet is opened and they're over five minutes old.
    func refreshMinutes() async {
        guard let f = forecast else { return }
        if let last = minutesLoaded, Date().timeIntervalSince(last) < 5 * 60 { return }
        await loadMinutes(at: CLLocation(latitude: f.latitude, longitude: f.longitude), for: placeChoice)
    }

    private func loadMinutes(at loc: CLLocation, for choice: PlaceChoice) async {
        var m = await WeatherKitProvider.minutes(at: loc)
        #if DEBUG
        if let demo = UserDefaults.standard.string(forKey: "demoMinutes") { m = DemoForecast.minutes(named: demo) }
        #endif
        // You may have picked another place while this was on its way.
        guard choice == placeChoice else { return }
        minuteRain = m
        minutesLoaded = Date()
        await keepReminderCurrent()
        await keepLiveCurrent()
    }

    private let location = LocationProvider()
    private var lateFixHooked = false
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
            if !lateFixHooked {
                lateFixHooked = true
                // Location was slow and we showed a best guess: move to the real place when it lands.
                location.onLateFix = { [weak self] _ in
                    guard let self, self.placeChoice.isCurrent else { return }
                    Task { await self.load() }
                }
            }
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
        minuteRain = nil
        Task { await loadMinutes(at: loc, for: choice) }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
