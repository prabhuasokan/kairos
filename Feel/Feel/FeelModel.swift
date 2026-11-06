import Foundation

/// What the air actually feels like on your skin, split into the parts that move it.
/// `feelC == airC + sunC + windC + humidityC + personalC`, so the breakdown always adds up.
struct FeelReading: Hashable {
    let airC: Double
    let sunC: Double
    let windC: Double
    let humidityC: Double
    let personalC: Double

    var feelC: Double { airC + sunC + windC + humidityC + personalC }

    var feelF: Int { Int((feelC.fahrenheit).rounded()) }
    var airF: Int { Int((airC.fahrenheit).rounded()) }

    /// Contributions converted to °F deltas (no 32° offset).
    var sunF: Int { Int((sunC * 1.8).rounded()) }
    var windF: Int { Int((windC * 1.8).rounded()) }
    var humidityF: Int { Int((humidityC * 1.8).rounded()) }
}

extension Double {
    var fahrenheit: Double { self * 9 / 5 + 32 }
}

/// The Feel number.
///
/// Based on Steadman's apparent temperature with solar radiation (the form the Australian
/// Bureau of Meteorology uses):  AT = Ta + 0.348·e − 0.70·ws + 0.70·Q/(ws+10) − 4.25
///
/// Adjustments, all deliberate and tunable:
/// - Below ~10°C the wind term blends into the NWS wind-chill delta, which matches how
///   cold wind actually bites better than Steadman's linear term.
/// - The humidity term (0.348·e − 4.25) is floored at 0 below 20°C: humidity only "matters"
///   to how you feel when it's warm, and a negative "humidity" row in winter reads as nonsense.
/// - Q (radiation absorbed by a person) is approximated as a fraction of sunlight on the
///   ground. `bodyAbsorption` = 0.10 puts full midday sun at about +5–6°C (+9–11°F).
///   NWS says direct sun can add up to ~15°F; that's a ceiling for full exposure, and people
///   move between sun and shade, so we sit below it. (Tuned against a real year: 0.13 made
///   sunny 80°F afternoons read as "hot" far too often.)
enum FeelCalculator {
    static var bodyAbsorption = 0.10
    /// "I run cold": negative. "I run hot": positive. °C.
    static var personalOffsetC = 0.0

    static func reading(for hour: HourSample, latitude: Double, longitude: Double) -> FeelReading {
        let ta = hour.airC
        let ws = min(max(hour.windMS, 0), 20)

        // Humidity: vapour pressure in hPa.
        let e = hour.humidity * 6.105 * exp(17.27 * ta / (237.7 + ta))
        var humidity = 0.348 * e - 4.25
        if ta < 20 { humidity = max(0, humidity) }

        // Wind: Steadman in the warm, wind chill in the cold, blended between 5 and 15°C.
        let steadmanWind = -0.70 * ws
        let chillWind = windChillDelta(airC: ta, windMS: ws)
        let coldness = min(1, max(0, (15 - ta) / 10))
        let wind = steadmanWind * (1 - coldness) + min(chillWind, 0) * coldness

        // Sun.
        let elevation = SolarPosition.elevation(at: hour.date, latitude: latitude, longitude: longitude)
        let ghi = SolarPosition.irradiance(elevationDegrees: elevation, cloudCover: hour.cloudCover)
        let q = bodyAbsorption * ghi
        let sun = 0.70 * q / (ws + 10)

        return FeelReading(airC: ta, sunC: sun, windC: wind, humidityC: humidity, personalC: personalOffsetC)
    }

    /// NWS/Environment Canada wind chill minus air temp. Wind measured at 10 m, km/h.
    private static func windChillDelta(airC t: Double, windMS: Double) -> Double {
        let v = windMS * 3.6
        guard v > 4.8 else { return 0 }
        let p = pow(v, 0.16)
        let wc = 13.12 + 0.6215 * t - 11.37 * p + 0.3965 * t * p
        return wc - t
    }

    /// Wet-bulb temperature (Stull 2011). Not shown as the headline. Used only as a danger check.
    static func wetBulbC(airC t: Double, humidity: Double) -> Double {
        let rh = max(5, min(99, humidity * 100))
        return t * atan(0.151977 * sqrt(rh + 8.313659)) + atan(t + rh) - atan(rh - 1.676331)
            + 0.00391838 * pow(rh, 1.5) * atan(0.023101 * rh) - 4.686035
    }
}

// MARK: - Words

enum FeelWords {
    static func word(forF f: Int) -> String {
        switch f {
        case ..<20: "frigid"
        case ..<33: "bitter"
        case ..<45: "cold"
        case ..<55: "chilly"
        case ..<65: "cool"
        case ..<76: "comfortable"
        case ..<86: "warm"
        case ..<96: "hot"
        default: "brutal"
        }
    }

    /// One plain sentence: why the number isn't the thermometer, plus anything wet coming.
    static func sentence(reading r: FeelReading, hour: HourSample, upcoming: [HourSample]) -> String {
        var parts: [String] = []

        // Danger first. Wet bulb ≥ 28°C is where outdoor effort gets risky.
        if FeelCalculator.wetBulbC(airC: hour.airC, humidity: hour.humidity) >= 28 {
            parts.append("Dangerously muggy. Your sweat can't cool you.")
        } else {
            let factors: [(name: String, f: Int)] = [
                ("sun", r.sunF), ("wind", r.windF), ("humidity", r.humidityF)
            ].filter { abs($0.f) >= 2 }.sorted { abs($0.f) > abs($1.f) }

            if factors.isEmpty {
                parts.append("Feels like it reads.")
            } else if factors.count >= 2 && (factors[0].f > 0) != (factors[1].f > 0) {
                let up = factors.first { $0.f > 0 }!, down = factors.first { $0.f < 0 }!
                parts.append("\(up.name.capitalized) adds \(up.f)°, \(down.name) takes \(abs(down.f))°.")
            } else {
                let top = factors[0]
                let delta = r.feelF - r.airF
                let dir = delta >= 0 ? "warmer" : "colder"
                let cause: String = switch top.name {
                case "sun": "the sun's doing it"
                case "wind": "the wind's doing it"
                default: r.humidityF > 0 ? "the air is sticky" : "the air is dry"
                }
                parts.append("\(abs(delta))° \(dir) than it reads, \(cause).")
            }
        }

        // Wet stuff.
        if hour.sky.isWet || hour.precipMMPerHour > 0.2 {
            parts.append(hour.precipMMPerHour > 4 ? "Pouring." : "Raining.")
            if let dry = upcoming.first(where: { !$0.sky.isWet && $0.precipChance < 0.3 }) {
                parts.append("Dry by \(dry.date.hourLabel).")
            }
        } else if hour.sky == .snow {
            parts.append("Snowing.")
        } else if let wet = upcoming.prefix(12).first(where: { $0.precipChance >= 0.5 }) {
            parts.append("Rain from \(wet.date.hourLabel).")
        }

        return parts.joined(separator: " ")
    }
}

extension Date {
    /// "4 pm" on the given place's clock.
    func hourLabel(in timeZone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .abbreviated))
        style.timeZone = timeZone
        return formatted(style).lowercased().replacingOccurrences(of: " ", with: "")
    }

    var hourLabel: String {
        formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated))).lowercased()
            .replacingOccurrences(of: " ", with: "")
    }
}

extension Calendar {
    /// The current calendar, set to a place's time zone.
    static func `in`(_ timeZone: TimeZone) -> Calendar {
        var c = Calendar.current
        c.timeZone = timeZone
        return c
    }
}
