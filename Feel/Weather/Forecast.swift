import Foundation

/// The handful of sky states the app cares about. Drives the scene and the glass.
enum Sky: String, Hashable {
    case clear, partlyCloudy, cloudy, fog, rain, snow, storm

    var label: String {
        switch self {
        case .clear: "Clear"
        case .partlyCloudy: "Partly cloudy"
        case .cloudy: "Cloudy"
        case .fog: "Foggy"
        case .rain: "Rain"
        case .snow: "Snow"
        case .storm: "Storms"
        }
    }

    var isWet: Bool { self == .rain || self == .storm }
}

/// One hour of weather, in plain SI units. Everything downstream works from this.
struct HourSample: Identifiable, Hashable {
    var id: Date { date }
    let date: Date
    let airC: Double           // air temperature, °C
    let humidity: Double       // relative humidity, 0...1
    let windMS: Double         // sustained wind, m/s
    let gustMS: Double         // gusts, m/s
    let cloudCover: Double     // 0...1
    let uvIndex: Int
    let precipChance: Double   // 0...1
    let precipMMPerHour: Double
    let sky: Sky
    /// Direction the wind blows from, degrees. Optional because not every source has it.
    var windFromDegrees: Double? = nil
    /// Explicit precipitation type when the source knows it (sleet, drizzle…); else inferred.
    var precipKind: PrecipKind? = nil
}

struct Forecast {
    let place: String
    let latitude: Double
    let longitude: Double
    let hours: [HourSample]
    /// True when this is generated sample data rather than a live forecast.
    let isSample: Bool
    /// The place's own clock: hours, the dial and "rain from 4 pm" all use it.
    var timeZone: TimeZone = .current
    /// True when this is wherever you are, not a place you picked.
    var isCurrentLocation: Bool = true
}
