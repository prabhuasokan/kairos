import SwiftUI

/// The sea itself, alive: swell at the real height and period rolling in past a sea stack, the tide
/// standing where it stands on the rocks, all lit by the moon as it is right now (or the sun by
/// day). Drawn by Shaders/Sea.metal, one ray-traced picture per frame.
///
/// Two liberties, both for the picture's sake: the camera always looks towards the light, since
/// the app doesn't know which way your beach faces; and a high moon is drawn lower than it is, so
/// it stays in the frame above the water it lights.
struct SeaScene: View {
    let swell: Swell?
    let tideMetres: Double
    let wetMetres: Double              // how high the water recently reached: the wet mark on the rocks
    let moon: MoonMoment
    let sunAltitude: Double            // degrees
    var sound = false                  // play the sea as well as draw it

    @State private var motion = SeaMotion()
    private let start = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            let look = SeaLook(moon: moon, sunAltitude: sunAltitude)
            let m = motion.step(to: timeline.date, hs: swell?.metres ?? 0.6, period: swell?.seconds ?? 9,
                                level: tideMetres, wet: wetMetres)
            let _ = sound ? SeaSound.shared.follow(hs: m.hs, period: m.period) : ()
            Rectangle()
                .fill(.black)
                .visualEffect { content, proxy in
                    content.colorEffect(ShaderLibrary.moonlitSea(
                        .float2(proxy.size),
                        .float(timeline.date.timeIntervalSince(start)),
                        .float(m.hs), .float(m.period),
                        .float4(m.phase.x, m.phase.y, m.phase.z, m.phase.w),
                        .float(m.level), .float(m.wet),
                        .float3(look.light.x, look.light.y, look.light.z),
                        .float3(look.lightColour.x, look.lightColour.y, look.lightColour.z),
                        .float3(look.zenith.x, look.zenith.y, look.zenith.z),
                        .float3(look.horizon.x, look.horizon.y, look.horizon.z),
                        .float3(look.deep.x, look.deep.y, look.deep.z),
                        .float(look.stars), .float(look.disc),
                        .float3(look.phaseDir.x, look.phaseDir.y, look.phaseDir.z),
                        .float(look.exposure)))
                }
        }
        .accessibilityElement()
        .accessibilityLabel("The sea, drawn as it is at this moment")
    }
}

/// Keeps the sea moving smoothly while the numbers under it change. Each swell train's place in
/// its cycle is carried forward frame by frame, so turning the dial to a different height or
/// period eases the water into it and never makes it jump.
final class SeaMotion {
    struct Now { var hs: Float; var period: Float; var level: Float; var wet: Float; var phase: SIMD4<Float> }

    private var hs: Double?, period: Double?, level: Double?, wet: Double?
    private var phase = SIMD4<Double>(0.0, 1.7, 3.9, 5.1)
    private var last: Date?
    private static let periods = [1.00, 0.88, 1.13, 0.78]        // as in Sea.metal

    func step(to now: Date, hs: Double, period: Double, level: Double, wet: Double) -> Now {
        let dt = min(max(last.map { now.timeIntervalSince($0) } ?? 0, 0), 0.1)
        last = now
        let ease = 1 - exp(-dt * 2.5)
        func toward(_ current: Double?, _ target: Double) -> Double { (current ?? target) + (target - (current ?? target)) * ease }
        self.hs = toward(self.hs, hs)
        self.period = toward(self.period, max(period, 3))
        self.level = toward(self.level, level)
        self.wet = toward(self.wet, wet)
        for i in 0..<4 {
            phase[i] = (phase[i] + 2 * .pi / (self.period! * Self.periods[i]) * dt).truncatingRemainder(dividingBy: 2 * .pi)
        }
        return Now(hs: Float(self.hs!), period: Float(self.period!), level: Float(self.level!), wet: Float(self.wet!),
                   phase: SIMD4<Float>(Float(phase[0]), Float(phase[1]), Float(phase[2]), Float(phase[3])))
    }
}

/// The light and colour of the moment: where the moon or sun stands, how strong it is, and what
/// colour the sky and the deep water are.
struct SeaLook {
    var light = SIMD3<Float>(0.2, 0.3, 1)
    var lightColour = SIMD3<Float>(0, 0, 0)
    var zenith = SIMD3<Float>(0, 0, 0), horizon = SIMD3<Float>(0, 0, 0), deep = SIMD3<Float>(0, 0, 0)
    var stars: Float = 1
    var disc: Float = 0                 // 0 none, 1 moon, 2 sun
    var phaseDir = SIMD3<Float>(0, 0, 1)
    var exposure: Float = 2.4

    init(moon: MoonMoment, sunAltitude: Double) {
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
            let t = min(max((x - a) / (b - a), 0), 1)
            return t * t * (3 - 2 * t)
        }
        func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * t }
        let day = smooth(-6, 8, sunAltitude)
        let dusk = exp(-pow((sunAltitude + 1) / 5, 2))

        var colour = SIMD3<Double>(0, 0, 0)
        var altitude = 10.0
        var moonlight = 0.0
        if sunAltitude > -1.5 {
            colour = mix(SIMD3(1.0, 0.50, 0.20), SIMD3(1.0, 0.96, 0.90), smooth(0, 18, sunAltitude)) * (2.2 * smooth(-1.5, 6, sunAltitude))
            altitude = sunAltitude
            disc = sunAltitude > -0.6 ? 2 : 0
        } else if moon.altitude > -0.6 {
            moonlight = (0.10 + 0.90 * pow(moon.illumination, 1.5)) * smooth(-0.6, 4, moon.altitude)
            // Low on the horizon the moon comes up amber.
            colour = mix(SIMD3(1.0, 0.72, 0.42), SIMD3(0.72, 0.82, 1.0), smooth(0, 9, moon.altitude)) * moonlight
            altitude = moon.altitude
            disc = 1
            let i = moon.phaseAngle, a = moon.brightLimbFromUp
            phaseDir = SIMD3(Float(-sin(i) * sin(a)), Float(sin(i) * cos(a)), Float(cos(i)))
        }
        // Drawn altitude: true near the horizon, eased so a high moon still sits in the frame.
        let shown = (2 + 10 * (1 - exp(-max(altitude, 0) / 22))) * .pi / 180
        let azimuth = 0.20
        light = SIMD3(Float(sin(azimuth) * cos(shown)), Float(sin(shown)), Float(cos(azimuth) * cos(shown)))
        lightColour = SIMD3<Float>(colour)

        let glow = SIMD3<Double>(0.010, 0.016, 0.030) * moonlight
        let z = mix(SIMD3(0.003, 0.006, 0.018) + glow * 0.5, SIMD3(0.14, 0.30, 0.58), day) + SIMD3(0.08, 0.04, 0.10) * dusk * 0.6
        let h = mix(SIMD3(0.010, 0.018, 0.036) + glow, SIMD3(0.52, 0.66, 0.80), day) + SIMD3(0.55, 0.22, 0.06) * dusk * 0.7
        zenith = SIMD3<Float>(z)
        horizon = SIMD3<Float>(h)
        deep = SIMD3<Float>(mix(SIMD3(0.004, 0.016, 0.026), SIMD3(0.015, 0.10, 0.14), day))
        stars = Float((1 - day) * (1 - 0.55 * moonlight))
        // Eyes open wider on a dark night.
        exposure = Float(1.1 + (1 - day) * (0.5 + 1.6 * (1 - moonlight)))
    }
}

#if DEBUG
/// Filming (`-seaFull YES -seaFilmHours 7.5`): nothing but the sea, edge to edge, at a calm staged
/// size, lit for the chosen hour. The teaser opens on this before pulling back to the app.
struct SeaFullFilm: View {
    let latitude: Double
    let longitude: Double
    @State private var tides: Tides?
    private let date: Date = {
        let d = UserDefaults.standard
        return Date().addingTimeInterval((d.object(forKey: "seaFilmHours") == nil ? 8 : d.double(forKey: "seaFilmHours")) * 3600)
    }()

    var body: some View {
        SeaScene(swell: Swell(metres: 0.6, seconds: 9, fromDegrees: 270),
                 tideMetres: (tides?.height(at: date) ?? 4) * 0.3048, wetMetres: ((tides?.height(at: date) ?? 4) + 1.5) * 0.3048,
                 moon: MoonMath.moment(at: date, latitude: latitude, longitude: longitude),
                 sunAltitude: SolarPosition.elevation(at: date, latitude: latitude, longitude: longitude))
            .ignoresSafeArea()
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .task { tides = try? await Ocean.tides(latitude: latitude, longitude: longitude) }
    }
}
#endif
