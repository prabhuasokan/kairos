import Foundation

/// Where the moon is and how it's lit, worked out on the phone (no network). Low-precision series
/// from the Astronomical Almanac: the moon's place is good to about a third of a degree, which puts
/// rise and set within a couple of minutes and the phase well inside what the eye can tell.
struct MoonMoment {
    /// Share of the disc that's lit, 0 (new) to 1 (full).
    let illumination: Double
    /// Sun–moon–Earth angle in radians: 0 at full, π at new.
    let phaseAngle: Double
    /// How far the moon is ahead of the sun along the sky, 0..<360°. 0 new, 90 first quarter, 180 full.
    let elongation: Double
    /// Which way the lit edge points as you look up, in radians anticlockwise from straight up.
    let brightLimbFromUp: Double
    /// How far the moon's north is turned from straight up, in radians clockwise.
    let northFromUp: Double
    /// Degrees above the horizon (negative when it's down).
    let altitude: Double
    /// Distance in kilometres.
    let distanceKm: Double

    var isWaxing: Bool { elongation < 180 }

    /// "Waxing Crescent", "Full Moon"... The four named moments last about a day each.
    var phaseName: String {
        let e = elongation, slack = 6.1          // the moon gains ~12.2° on the sun a day
        if e < slack || e > 360 - slack { return "New Moon" }
        if abs(e - 90) < slack { return "First Quarter" }
        if abs(e - 180) < slack { return "Full Moon" }
        if abs(e - 270) < slack { return "Last Quarter" }
        switch e {
        case ..<90: return "Waxing Crescent"
        case ..<180: return "Waxing Gibbous"
        case ..<270: return "Waning Gibbous"
        default: return "Waning Crescent"
        }
    }
}

enum MoonMath {
    private static let rad = Double.pi / 180

    private static func norm(_ deg: Double) -> Double {
        let d = deg.truncatingRemainder(dividingBy: 360)
        return d < 0 ? d + 360 : d
    }

    private struct Sky { let ra: Double, dec: Double, lon: Double, dist: Double }   // radians; lon in degrees

    private static func days(_ date: Date) -> Double { date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545.0 }

    private static func equatorial(lon: Double, lat: Double, n: Double) -> (ra: Double, dec: Double) {
        let e = (23.439 - 0.0000004 * n) * rad, l = lon * rad, b = lat * rad
        let ra = atan2(sin(l) * cos(e) - tan(b) * sin(e), cos(l))
        let dec = asin(sin(b) * cos(e) + cos(b) * sin(e) * sin(l))
        return (ra, dec)
    }

    private static func sun(_ n: Double) -> Sky {
        let g = (357.528 + 0.9856003 * n) * rad
        let lon = norm(280.460 + 0.9856474 * n + 1.915 * sin(g) + 0.020 * sin(2 * g))
        let eq = equatorial(lon: lon, lat: 0, n: n)
        let au = 1.00014 - 0.01671 * cos(g) - 0.00014 * cos(2 * g)
        return Sky(ra: eq.ra, dec: eq.dec, lon: lon, dist: au * 149_597_870.7)
    }

    private static func moon(_ n: Double) -> Sky {
        let t = n / 36_525
        func s(_ a: Double, _ b: Double) -> Double { sin((a + b * t) * rad) }
        func c(_ a: Double, _ b: Double) -> Double { cos((a + b * t) * rad) }
        let lon = norm(218.32 + 481_267.881 * t
                       + 6.29 * s(135.0, 477_198.87) - 1.27 * s(259.3, -413_335.36)
                       + 0.66 * s(235.7, 890_534.22) + 0.21 * s(269.9, 954_397.74)
                       - 0.19 * s(357.5, 35_999.05) - 0.11 * s(186.5, 966_404.03))
        let lat = 5.13 * s(93.3, 483_202.02) + 0.28 * s(228.2, 960_400.89)
                - 0.28 * s(318.3, 6_003.15) - 0.17 * s(217.6, -407_332.21)
        let parallax = 0.9508 + 0.0518 * c(135.0, 477_198.87) + 0.0095 * c(259.3, -413_335.36)
                     + 0.0078 * c(235.7, 890_534.22) + 0.0028 * c(269.9, 954_397.74)
        let eq = equatorial(lon: lon, lat: lat, n: n)
        return Sky(ra: eq.ra, dec: eq.dec, lon: lon, dist: 6_378.14 / sin(parallax * rad))
    }

    /// Local hour angle of a point on the sky, radians.
    private static func hourAngle(ra: Double, n: Double, longitude: Double) -> Double {
        let gmst = norm((18.697374558 + 24.06570982441908 * n) * 15)
        return (gmst + longitude) * rad - ra
    }

    static func moment(at date: Date, latitude: Double, longitude: Double) -> MoonMoment {
        let n = days(date), s = sun(n), m = moon(n)
        // Angle between them on the sky, then the angle at the moon (the sun is not infinitely far).
        let cosPsi = sin(s.dec) * sin(m.dec) + cos(s.dec) * cos(m.dec) * cos(s.ra - m.ra)
        let psi = acos(max(-1, min(1, cosPsi)))
        let phase = atan2(s.dist * sin(psi), m.dist - s.dist * cos(psi))
        // Bright limb: measured from celestial north towards east (anticlockwise on the sky).
        let limb = atan2(cos(s.dec) * sin(s.ra - m.ra),
                         sin(s.dec) * cos(m.dec) - cos(s.dec) * sin(m.dec) * cos(s.ra - m.ra))
        let h = hourAngle(ra: m.ra, n: n, longitude: longitude), lat = latitude * rad
        // Parallactic angle: how far celestial north leans clockwise from straight up.
        let q = atan2(sin(h), tan(lat) * cos(m.dec) - sin(m.dec) * cos(h))
        let sinAlt = sin(lat) * sin(m.dec) + cos(lat) * cos(m.dec) * cos(h)
        return MoonMoment(illumination: (1 + cos(phase)) / 2, phaseAngle: phase,
                          elongation: norm(m.lon - s.lon), brightLimbFromUp: limb - q, northFromUp: q,
                          altitude: asin(max(-1, min(1, sinAlt))) / rad, distanceKm: m.dist)
    }

    /// Moonrise and moonset inside a span of time (usually one local day). Either can be missing:
    /// about once a month the moon doesn't rise, or doesn't set, on a given calendar day.
    static func riseAndSet(in span: DateInterval, latitude: Double, longitude: Double) -> (rise: Date?, set: Date?) {
        // The moon's upper edge on the horizon: parallax lifts it, refraction and its own radius too.
        func height(_ d: Date) -> Double { moment(at: d, latitude: latitude, longitude: longitude).altitude - 0.125 }
        var rise: Date?, set: Date?
        let step: TimeInterval = 600
        var a = span.start, ha = height(a)
        while a < span.end {
            let b = min(a.addingTimeInterval(step), span.end), hb = height(b)
            if (ha < 0) != (hb < 0) {
                var lo = a, hi = b, hlo = ha
                for _ in 0..<12 {
                    let mid = lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2), hm = height(mid)
                    if (hm < 0) == (hlo < 0) { lo = mid; hlo = hm } else { hi = mid }
                }
                if ha < 0 { rise = rise ?? lo } else { set = set ?? lo }
            }
            a = b; ha = hb
        }
        return (rise, set)
    }

    /// The next moment the moon reaches a point in its month: 0 new, 180 full.
    static func next(elongation target: Double, after date: Date) -> Date {
        func gap(_ d: Date) -> Double {            // degrees still to go, 0..<360
            let n = days(d)
            return norm(target - norm(moon(n).lon - sun(n).lon))
        }
        // The moon closes about 12.19° a day; step most of the way, then walk in.
        var d = date.addingTimeInterval(gap(date) / 12.19 * 86_400 * 0.98)
        for _ in 0..<8 {
            let g = gap(d)
            let signed = g > 180 ? g - 360 : g
            d = d.addingTimeInterval(signed / 12.19 * 86_400)
        }
        return d > date ? d : next(elongation: target, after: date.addingTimeInterval(86_400))
    }
}
