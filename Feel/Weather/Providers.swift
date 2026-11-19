import Foundation
import CoreLocation
import WeatherKit

protocol ForecastProvider {
    func hours(at location: CLLocation) async throws -> [HourSample]
}

// MARK: - Live: Apple WeatherKit

/// Needs the WeatherKit capability (Apple Developer Program). Until then this throws and
/// the app falls back to `SampleProvider`.
struct WeatherKitProvider: ForecastProvider {
    /// Apple requires showing the Apple Weather mark and a link to its legal/data-sources page
    /// wherever WeatherKit data appears. Both come from the service, never hard-coded.
    static func attribution() async -> WeatherAttribution? {
        try? await WeatherService.shared.attribution
    }

    func hours(at location: CLLocation) async throws -> [HourSample] {
        let hourly = try await WeatherService.shared.weather(for: location, including: .hourly)
        let start = Date().addingTimeInterval(-3600)
        return hourly.forecast
            .filter { $0.date >= start }
            .prefix(25)
            .map { h in
                HourSample(
                    date: h.date,
                    airC: h.temperature.converted(to: .celsius).value,
                    humidity: h.humidity,
                    windMS: h.wind.speed.converted(to: .metersPerSecond).value,
                    gustMS: h.wind.gust?.converted(to: .metersPerSecond).value ?? 0,
                    cloudCover: h.cloudCover,
                    uvIndex: h.uvIndex.value,
                    precipChance: h.precipitationChance,
                    precipMMPerHour: h.precipitationAmount.converted(to: .millimeters).value,
                    sky: Sky(h.condition),
                    windFromDegrees: h.wind.direction.converted(to: .degrees).value
                )
            }
    }
}

// MARK: - Live: the next hour, minute by minute

extension WeatherKitProvider {
    /// Minute-by-minute precipitation for the next hour. Nil where Apple doesn't offer it
    /// (it's regional) or when it can't be reached; the walk card simply doesn't appear then.
    static func minutes(at location: CLLocation) async -> MinuteRain? {
        let result: WeatherKit.Forecast<MinuteWeather>?
        do { result = try await WeatherService.shared.weather(for: location, including: .minute) }
        catch {
            #if DEBUG
            NSLog("Kairos minutes: unavailable. %@", "\(error)")
            #endif
            return nil
        }
        guard let f = result else {
            #if DEBUG
            NSLog("Kairos minutes: none offered here")
            #endif
            return nil
        }
        let now = Date()
        let mins = Array(f.forecast.filter { $0.date > now.addingTimeInterval(-60) }.prefix(60))
        guard mins.count >= 30, let first = mins.first else { return nil }
        let rates = mins.map { m -> Double in
            m.precipitationChance < 0.3 ? 0 : (mmPerHour(m.precipitationIntensity) * 10).rounded() / 10
        }
        // What's falling, by the most common kind among the wet minutes.
        let kinds = mins.filter { $0.precipitationChance >= 0.3 }.map(\.precipitation)
        let counts = Dictionary(kinds.map { ($0, 1) }, uniquingKeysWith: +)
        let kind: MinuteRain.Kind = switch counts.max(by: { $0.value < $1.value })?.key {
        case .snow: .snow
        case .sleet, .mixed: .sleet
        case .hail: .hail
        default: .rain
        }
        #if DEBUG
        let wettest = mins.max { $0.precipitationIntensity.value < $1.precipitationIntensity.value }
        NSLog("Kairos minutes: %@", "\(mins.count) from \(first.date), wettest \(String(describing: wettest?.precipitationIntensity)) "
              + "chance \(wettest?.precipitationChance ?? 0), max chance \(mins.map(\.precipitationChance).max() ?? 0)")
        NSLog("Kairos minutes rates: %@", rates.map { String(format: "%.1f", $0) }.joined(separator: " "))
        #endif
        return MinuteRain(start: first.date, rates: rates, kind: kind)
    }

    /// WeatherKit gives minute intensity as a speed in its own "mm/h" unit. Going through metres
    /// per second keeps it right whatever unit it arrives in (1 mm/h = 1 / 3,600,000 m/s).
    static func mmPerHour(_ m: Measurement<UnitSpeed>) -> Double {
        max(0, m.converted(to: .metersPerSecond).value * 3_600_000)
    }
}

extension Sky {
    init(_ c: WeatherCondition) {
        switch c {
        case .clear, .mostlyClear, .hot, .frigid: self = .clear
        case .partlyCloudy: self = .partlyCloudy
        case .mostlyCloudy, .cloudy, .breezy, .windy: self = .cloudy
        case .foggy, .haze, .smoky, .blowingDust: self = .fog
        case .drizzle, .rain, .heavyRain, .sunShowers, .freezingDrizzle, .freezingRain: self = .rain
        case .snow, .flurries, .heavySnow, .sleet, .blizzard, .blowingSnow, .wintryMix, .sunFlurries, .hail: self = .snow
        case .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms,
             .tropicalStorm, .hurricane: self = .storm
        @unknown default: self = .cloudy
        }
    }
}

// MARK: - Sample data

/// A believable late-autumn day in New York, anchored to the current hour:
/// foggy morning, sunny breezy midday, rain moving in for the evening, clearing overnight.
struct SampleProvider: ForecastProvider {
    func hours(at location: CLLocation) async throws -> [HourSample] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .hour, for: Date())!.start
        return (0..<25).map { i in
            let date = start.addingTimeInterval(Double(i) * 3600)
            let hr = Double(cal.component(.hour, from: date))

            // Diurnal curve: low ~5 am (6°C), high ~2 pm (14°C).
            let phase = cos((hr - 14) / 24 * 2 * .pi)
            let air = 10 + 4 * phase

            let rainy = (16...21).contains(Int(hr))
            let foggy = (4...8).contains(Int(hr))
            let sky: Sky = rainy ? (hr == 18 ? .storm : .rain)
                : foggy ? .fog
                : (10...15).contains(Int(hr)) ? .partlyCloudy
                : hr >= 22 || hr < 4 ? .clear : .cloudy

            let wind = 2.5 + 4.5 * max(0, phase) + (rainy ? 2 : 0)
            let humidity = rainy ? 0.94 : foggy ? 0.97 : 0.62 - 0.18 * max(0, phase)
            let cloud: Double = switch sky {
            case .clear: 0.08
            case .partlyCloudy: 0.35
            case .cloudy: 0.75
            default: 0.95
            }
            let chance: Double = rainy ? 0.85 : (hr == 15 ? 0.55 : 0.1)
            let mm: Double = rainy ? (hr == 18 ? 6 : 1.5) : 0

            return HourSample(date: date, airC: air - (rainy ? 1.5 : 0), humidity: humidity,
                              windMS: wind, gustMS: wind * 1.6, cloudCover: cloud,
                              uvIndex: Int(max(0, 3 * phase * (1 - cloud))),
                              precipChance: chance, precipMMPerHour: mm, sky: sky)
        }
    }
}
