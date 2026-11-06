import Foundation

/// Low-precision solar geometry (good to ~0.5°), enough to know how hard the sun is hitting you.
enum SolarPosition {
    /// Sun elevation above the horizon in degrees. Negative means below the horizon.
    static func elevation(at date: Date, latitude: Double, longitude: Double) -> Double {
        let rad = Double.pi / 180
        let jd = date.timeIntervalSince1970 / 86_400 + 2_440_587.5
        let n = jd - 2_451_545.0

        let meanLong = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360)
        let meanAnomaly = (357.528 + 0.9856003 * n) * rad
        let eclipticLong = (meanLong + 1.915 * sin(meanAnomaly) + 0.020 * sin(2 * meanAnomaly)) * rad
        let obliquity = (23.439 - 0.0000004 * n) * rad

        let declination = asin(sin(obliquity) * sin(eclipticLong))
        let rightAscension = atan2(cos(obliquity) * sin(eclipticLong), cos(eclipticLong))

        var gmstHours = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24)
        if gmstHours < 0 { gmstHours += 24 }
        let hourAngle = (gmstHours * 15 + longitude) * rad - rightAscension

        let lat = latitude * rad
        let sinEl = sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle)
        return asin(max(-1, min(1, sinEl))) / rad
    }

    /// Global horizontal irradiance under a clear sky, W/m² (Haurwitz-style model).
    static func clearSkyIrradiance(elevationDegrees el: Double) -> Double {
        guard el > 0 else { return 0 }
        let s = sin(el * .pi / 180)
        return 1098 * s * exp(-0.057 / s)
    }

    /// Irradiance after clouds (Kasten–Czeplak).
    static func irradiance(elevationDegrees el: Double, cloudCover: Double) -> Double {
        clearSkyIrradiance(elevationDegrees: el) * (1 - 0.75 * pow(max(0, min(1, cloudCover)), 3.4))
    }
}
