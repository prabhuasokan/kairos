#if DEBUG
import Foundation

/// Staged forecasts for filming the teaser and App Store screenshots. Debug builds only,
/// switched on with a launch argument (`-demoForecast rainyAfternoon`); never in a release build.
enum DemoForecast {
    static func hours(named name: String, timeZone: TimeZone) -> [HourSample]? {
        switch name {
        case "rainyAfternoon": rainyAfternoon(timeZone: timeZone)
        case "clearDay": clearDay(timeZone: timeZone)
        case "coastDay": coastDay(timeZone: timeZone)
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

    /// A Southern California day with some of everything: a warm clear day, a golden dusk, a mild
    /// evening under broken cloud, then the marine layer rolling in for a foggy night and dawn.
    private static func coastDay(timeZone: TimeZone) -> [HourSample] {
        var cal = Calendar.current
        cal.timeZone = timeZone
        let now = Date()
        let start = cal.dateInterval(of: .hour, for: now)!.start
        let shift = Double(10 - cal.component(.hour, from: now)) * 3600
        return (0..<25).map { i in
            let real = start.addingTimeInterval(Double(i) * 3600 + shift)
            let h = cal.component(.hour, from: real)
            let sky: Sky
            let air: Double
            switch i {                       // hours after 10 am
            case 0...5: sky = .clear; air = 27.0 + Double(min(i, 3)) * 0.8           // to 3 pm
            case 6...8: sky = .clear; air = 25.0 - Double(i - 6) * 2.2               // 4 to 6 pm, dusk
            case 9...10: sky = .partlyCloudy; air = 19.0 - Double(i - 9) * 0.8       // 7, 8 pm
            case 11...13: sky = .cloudy; air = 17.0 - Double(i - 11) * 0.5           // 9 to 11 pm
            case 14...21: sky = .fog; air = 15.0 - Double(min(i, 20) - 14) * 0.25    // midnight to 7 am
            default: sky = .cloudy; air = 14.5 + Double(i - 22) * 1.2                // 8 to 10 am
            }
            let damp = sky == .fog ? 0.96 : sky == .cloudy ? 0.82 : sky == .partlyCloudy ? 0.65 : 0.32
            return HourSample(
                date: real, airC: air, humidity: damp,
                windMS: sky == .fog ? 0.8 : 2.5, gustMS: sky == .fog ? 1.5 : 4.0,
                cloudCover: sky == .fog || sky == .cloudy ? 1.0 : sky == .partlyCloudy ? 0.45 : 0.02,
                uvIndex: (10...15).contains(h) && sky == .clear ? 6 : 0,
                precipChance: 0, precipMMPerHour: 0, sky: sky, windFromDegrees: 270)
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

    /// Staged next hours for the walk card: `-demoMinutes pourThenDry`, `drizzleAllHour`, `dryHour`.
    static func minutes(named name: String) -> MinuteRain? {
        let start = Calendar.current.dateInterval(of: .minute, for: Date())!.start
        var rates: [Double] = []
        for m in 0..<60 {
            let x = Double(m)
            switch name {
            case "pourThenDry":
                // Pouring, easing from minute 20, dry by 28: the hour drawn in the concept pictures.
                if m < 20 { rates.append(11 + 2 * sin(x * 1.7)) }
                else if m < 28 { rates.append(2.4 * (28 - x) / 8) }
                else { rates.append(0) }
            case "drizzleAllHour": rates.append(1.0 + 0.4 * sin(x / 5))
            case "dryHour": rates.append(0)
            // Rain that stops two minutes from now: for testing the reminder end to end.
            case "stopsSoon": rates.append(m < 3 ? 3.0 : 0)
            default: return nil
            }
        }
        return MinuteRain(start: start, rates: rates.map { ($0 * 10).rounded() / 10 })
    }
}
#endif
