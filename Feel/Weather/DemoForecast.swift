#if DEBUG
import Foundation

/// Staged forecasts for filming the teaser and App Store screenshots. Debug builds only,
/// switched on with a launch argument (`-demoForecast rainyAfternoon`); never in a release build.
enum DemoForecast {
    static func hours(named name: String, timeZone: TimeZone) -> [HourSample]? {
        switch name {
        case "rainyAfternoon": rainyAfternoon(timeZone: timeZone)
        case "clearDay": clearDay(timeZone: timeZone)
        default: nil
        }
    }

    /// Modelled on a real Manhattan day in November: warm, humid drizzle until mid-afternoon,
    /// drying out by evening, a clear cool night and a bright, crisp morning.
    private static func rainyAfternoon(timeZone: TimeZone) -> [HourSample] {
        var cal = Calendar.current
        cal.timeZone = timeZone
        let now = Date()
        let start = cal.dateInterval(of: .hour, for: now)!.start
        // The story starts at 10 am local today, whatever the clock says, so the paintings are the
        // morning ones and the 9:41 status bar of the recordings reads true.
        let shift = Double(10 - cal.component(.hour, from: now)) * 3600
        return (0..<25).map { i in
            let real = start.addingTimeInterval(Double(i) * 3600 + shift)
            let h = cal.component(.hour, from: real)
            let rain = i < 5                     // 10 am to 3 pm today, once
            let drying = i >= 5 && i < 8
            let air: Double = switch h {
            case 10...14: 19.5
            case 15...17: 18.5 - Double(h - 15) * 1.0
            case 18...21: 15.5 - Double(h - 18) * 1.2
            case 22...23, 0...5: 11.0 - Double((h + 2) % 24) * 0.3
            default: 9.5 + Double(h - 6) * 0.9
            }
            let sky: Sky = rain ? .rain : drying ? .cloudy : h >= 19 || h < 6 ? .clear : .partlyCloudy
            return HourSample(
                date: real,
                airC: air,
                humidity: rain ? 0.91 : drying ? 0.80 : 0.62,
                windMS: rain ? 0.4 : 2.0,
                gustMS: rain ? 1.0 : 4.0,
                cloudCover: rain ? 1.0 : drying ? 0.75 : sky == .clear ? 0.05 : 0.3,
                uvIndex: rain ? 2 : 3,
                precipChance: rain ? 0.9 : drying ? 0.2 : 0.02,
                precipMMPerHour: rain ? 0.5 : 0,
                sky: sky,
                windFromDegrees: 200
            )
        }
    }

    /// A bright, warm, cloudless autumn day by the coast, cooling into a clear night.
    private static func clearDay(timeZone: TimeZone) -> [HourSample] {
        var cal = Calendar.current
        cal.timeZone = timeZone
        let now = Date()
        let start = cal.dateInterval(of: .hour, for: now)!.start
        let shift = Double(10 - cal.component(.hour, from: now)) * 3600
        return (0..<25).map { i in
            let real = start.addingTimeInterval(Double(i) * 3600 + shift)
            let h = cal.component(.hour, from: real)
            let air: Double = switch h {
            case 10...15: 27.0 + Double(min(h, 13) - 10) * 0.8
            case 16...18: 28.0 - Double(h - 15) * 1.8
            case 19...23: 21.5 - Double(h - 19) * 1.0
            case 0...5: 16.5 - Double(h) * 0.3
            default: 15.0 + Double(h - 6) * 2.5
            }
            let night = h >= 18 || h < 6
            return HourSample(
                date: real, airC: air, humidity: night ? 0.55 : 0.30,
                windMS: 2.5, gustMS: 4.0, cloudCover: 0.02,
                uvIndex: night ? 0 : 6, precipChance: 0, precipMMPerHour: 0,
                sky: .clear, windFromDegrees: 270)
        }
    }
}
#endif
