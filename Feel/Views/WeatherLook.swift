import Foundation
import CoreGraphics

/// How the scene and glass should look for a given hour. All values 0...1.
struct WeatherLook: Equatable {
    var daylight = 0.5, dusk = 0.0, cloud = 0.5, mist = 0.3, rain = 0.0
    var fog = 0.6, drops = 0.3, frost = 0.0

    static func from(_ h: HourSample, latitude: Double, longitude: Double) -> WeatherLook {
        let el = SolarPosition.elevation(at: h.date, latitude: latitude, longitude: longitude)
        let daylight = smoothstep(-6, 10, el)
        let dusk = exp(-pow((el - 1) / 6, 2)) * (h.sky == .clear || h.sky == .partlyCloudy ? 1 : 0.45)

        let wet = h.sky.isWet ? min(1, 0.45 + h.precipMMPerHour / 6) : 0
        let mist = h.sky == .fog ? 0.95 : clamp((h.humidity - 0.6) * 1.6, 0, 0.75)

        // The glass is always a little steamed: that's the signature. Humid and cool fogs it
        // more; hot and dry clears it.
        var fog = 0.28 + 0.5 * (h.humidity - 0.45)
        if h.airC < 12 { fog += 0.08 }
        if h.airC > 28 { fog -= 0.2 }
        fog = clamp(fog + wet * 0.08, 0.15, 0.62)

        return WeatherLook(
            daylight: daylight, dusk: dusk, cloud: h.cloudCover, mist: mist, rain: wet,
            fog: fog, drops: clamp(0.18 + wet * 0.35 + max(0, h.humidity - 0.85), 0, 0.6),
            frost: h.airC < 0 ? clamp(-h.airC / 8, 0, 1) : 0
        )
    }

    func moved(toward t: WeatherLook, by k: Double) -> WeatherLook {
        func l(_ a: Double, _ b: Double) -> Double { a + (b - a) * k }
        return WeatherLook(daylight: l(daylight, t.daylight), dusk: l(dusk, t.dusk), cloud: l(cloud, t.cloud),
                           mist: l(mist, t.mist), rain: l(rain, t.rain), fog: l(fog, t.fog),
                           drops: l(drops, t.drops), frost: l(frost, t.frost))
    }
}

private func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }
private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
}

/// Eases shader parameters frame by frame so scrubbing hours cross-fades the weather.
final class LookSmoother {
    private var current: WeatherLook?
    private var lastTime: Double?

    func step(toward target: WeatherLook, time: Double) -> WeatherLook {
        guard let c = current, let last = lastTime else {
            current = target; lastTime = time; return target
        }
        let dt = max(0, min(0.1, time - last))
        let next = c.moved(toward: target, by: 1 - exp(-dt * 5))
        current = next; lastTime = time
        return next
    }
}

/// Finger trail across the glass, packed as [x, y, age] triples for the shader.
final class WipeTrail {
    private var points: [(CGPoint, Date)] = []
    private let maxPoints = 64

    func add(_ p: CGPoint, at date: Date = Date()) {
        if let last = points.last, hypot(last.0.x - p.x, last.0.y - p.y) < 10 { return }
        points.append((p, date))
        if points.count > maxPoints { points.removeFirst(points.count - maxPoints) }
    }

    func shaderValues(at now: Date) -> [Float] {
        points.removeAll { now.timeIntervalSince($0.1) > 30 }
        guard !points.isEmpty else { return [-999, -999, 999] }
        return points.flatMap { [Float($0.0.x), Float($0.0.y), Float(now.timeIntervalSince($0.1))] }
    }
}
