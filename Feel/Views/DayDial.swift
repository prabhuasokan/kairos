import SwiftUI

/// The next 24 hours as a ring, with the morning anchored at the bottom where the eye lands
/// first: 6 am at the bottom, noon on the left, 6 pm at the top, midnight on the right.
/// Daylight sweeps up the left side, night fills the right.
///
/// Painted like a sun clock: every few minutes of the ring takes the color of the sky at that
/// moment, from the sun's real angle here (pale day, gold hour, a thin orange line at sunrise
/// and sunset, then civil, nautical and astronomical twilight into night). So each city, and each
/// season, gets its own dial. Clouds grey the daytime sky a little and rain darkens it.
/// Drag around it or tap to choose an hour.
struct DayDial: View {
    let hours: [HourSample]
    let latitude: Double
    let longitude: Double
    /// The place's clock, so its sunrise sits at its own 6:40 am, not the phone's.
    var timeZone: TimeZone = .current
    @Binding var selected: Int
    var size: CGFloat = 176
    private var calendar: Calendar { .in(timeZone) }

    private var count: Int { min(24, hours.count) }
    private var outer: CGFloat { size / 2 - 10 }
    private var inner: CGFloat { outer * 0.6 }

    var body: some View {
        ZStack {
            // The ring itself: frosted glass with the sky's colors washed through it, so the
            // painting glows behind, and feathered rims so it melts into the scene.
            ZStack {
                Annulus(inner: inner, outer: outer)
                    .fill(.ultraThinMaterial, style: FillStyle(eoFill: true))
                skyRing.opacity(0.66)

                // Faint light dividers so the hours still read inside long bands of one color.
                ForEach(0..<count, id: \.self) { i in
                    Capsule().fill(.white.opacity(0.09))
                        .frame(width: 0.8, height: outer - inner)
                        .offset(y: -(inner + outer) / 2)
                        .rotationEffect(angle(i, -0.5))
                    // Rain: a quiet pale-blue line along the inside edge of wet hours.
                    if wet(i) {
                        Wedge(start: angle(i, -0.5), end: angle(i, 0.5), inner: inner, outer: inner + 3)
                            .fill(Color(red: 0.72, green: 0.85, blue: 1).opacity(0.85))
                    }
                }

                // Sunrise and sunset: the thin orange line where the sky turns.
                ForEach(sunTimes(), id: \.self) { h in
                    Capsule().fill(Color(red: 0.95, green: 0.6, blue: 0.26))
                        .frame(width: 2, height: outer - inner)
                        .offset(y: -(inner + outer) / 2)
                        .rotationEffect(.degrees(degreesFromTop(hourOfDay: h)))
                }

                // The chosen hour: a soft wash of light.
                Wedge(start: angle(selected, -0.5), end: angle(selected, 0.5), inner: inner, outer: outer)
                    .fill(.white.opacity(0.24))
            }
            .mask(featherMask)

            // A hairline edge on the chosen hour, crisp above the feathered ring.
            Wedge(start: angle(selected, -0.5), end: angle(selected, 0.5), inner: inner - 1, outer: outer + 2)
                .stroke(.white.opacity(0.7), lineWidth: 1)

            // Hour numerals around the rim every 3 hours, like a clock face.
            ForEach(Array(stride(from: 0, to: 24, by: 3)), id: \.self) { h in
                Text(numeral(h))
                    .font(.system(size: 10, weight: .medium, design: .serif))
                    .foregroundStyle(.white.opacity(h % 12 == 0 ? 0.9 : 0.62))
                    .offset(polar(outer + 9, .degrees(degreesFromTop(hourOfDay: Double(h)))))
                    .allowsHitTesting(false)
            }

            // Now: a bright tick reaching just past the ring.
            Capsule().fill(.white.opacity(0.92))
                .frame(width: 1.5, height: outer - inner + 8)
                .offset(y: -(inner + outer) / 2)
                .rotationEffect(.degrees(degreesFromTop(hourOfDay: nowHourOfDay)))

            // Hand toward the chosen hour
            Capsule().fill(.white.opacity(0.4))
                .frame(width: 1.5, height: inner - 14)
                .offset(y: -(inner - 14) / 2)
                .rotationEffect(angle(selected, 0))

            centerLabel
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { pick($0.location) })
        .sensoryFeedback(.selection, trigger: selected)
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityElement()
        .accessibilityLabel("Hour")
        .accessibilityValue(accessibilityValue)
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: selected = min(count - 1, selected + 1)
            case .decrement: selected = max(0, selected - 1)
            @unknown default: break
            }
        }
    }

    private var centerLabel: some View {
        let h = hours[safe: selected]
        return VStack(spacing: 0) {
            Text(selected == 0 ? "Now" : (h?.date.hourLabel(in: timeZone) ?? ""))
                .font(.system(size: 22, weight: .regular, design: .serif))
                .contentTransition(.identity)   // the hour reads at once
            if let h, selected != 0, !calendar.isDateInToday(h.date) {
                Text("tomorrow")
                    .font(.system(.caption, design: .serif).italic())
                    .opacity(0.7)
            }
        }
        .foregroundStyle(.white)
        .frame(width: inner * 1.6)
        .minimumScaleFactor(0.7)
        .allowsHitTesting(false)
    }

    // MARK: Sky palette

    /// The ring in 5-minute steps, each the color of the sky at that moment.
    private var skyRing: some View {
        Canvas { ctx, sz in
            guard let start = hours.first?.date else { return }
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let stepMinutes = 5.0
            let steps = Int(24 * 60 / stepMinutes)
            for s in 0..<steps {
                let t = start.addingTimeInterval(Double(s) * stepMinutes * 60)
                let h0 = hourOfDay(date: t)
                // A hair of overlap so no seams show between steps.
                let a0 = Angle.degrees(degreesFromTop(hourOfDay: h0) - 90)
                let a1 = Angle.degrees(degreesFromTop(hourOfDay: h0 + stepMinutes / 60) - 90 + 0.2)
                var p = Path()
                p.addArc(center: c, radius: outer, startAngle: a0, endAngle: a1, clockwise: false)
                p.addArc(center: c, radius: inner, startAngle: a1, endAngle: a0, clockwise: true)
                p.closeSubpath()
                let hour = hours[safe: min(count - 1, Int(Double(s) * stepMinutes / 60))]
                ctx.fill(p, with: .color(skyColor(at: t, hour: hour)))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    /// The sky's color from the sun's angle, the way a sun clock paints it.
    private func skyColor(at t: Date, hour: HourSample?) -> Color {
        let el = SolarPosition.elevation(at: t, latitude: latitude, longitude: longitude)
        var rgb: (r: Double, g: Double, b: Double)
        if el >= 6 { rgb = (0.69, 0.73, 0.80) }            // day
        else if el >= 0 { rgb = (0.80, 0.73, 0.47) }       // golden hour
        else if el >= -0.83 { rgb = (0.85, 0.52, 0.20) }   // the sun on the horizon
        else if el >= -6 { rgb = (0.43, 0.48, 0.62) }      // civil twilight
        else if el >= -12 { rgb = (0.22, 0.32, 0.52) }     // nautical twilight
        else if el >= -18 { rgb = (0.11, 0.15, 0.29) }     // astronomical twilight
        else { rgb = (0.07, 0.09, 0.18) }                  // night: deep blue, never a black hole

        if let h = hour {
            // Overcast greys the lit sky; rain and snow darken it.
            let lit = min(1, max(0, (el + 6) / 12))
            let k = h.cloudCover * 0.55 * lit
            rgb = (rgb.r + (0.56 - rgb.r) * k, rgb.g + (0.58 - rgb.g) * k, rgb.b + (0.61 - rgb.b) * k)
            if h.sky.isWet || h.sky == .snow { rgb = (rgb.r * 0.82, rgb.g * 0.82, rgb.b * 0.86) }
        }
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    // MARK: Geometry

    private var nowHourOfDay: Double {
        #if DEBUG
        // A staged demo forecast runs on its own clock; keep the now tick with it.
        if UserDefaults.standard.string(forKey: "demoForecast") != nil, let first = hours.first {
            return hourOfDay(date: first.date.addingTimeInterval(15 * 60))
        }
        #endif
        return hourOfDay(date: Date())
    }

    private func hourOfDay(date d: Date) -> Double {
        let c = calendar.dateComponents([.hour, .minute, .second], from: d)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60 + Double(c.second ?? 0) / 3600
    }

    private func hourOfDay(_ i: Int) -> Double {
        guard let d = hours[safe: i]?.date else { return 0 }
        return hourOfDay(date: d)
    }

    /// Where an hour sits, clockwise from the top. 6 am is at the bottom (180°), then
    /// noon left, 6 pm top, midnight right.
    static let morningHour = 6.0
    private func degreesFromTop(hourOfDay h: Double) -> Double {
        (h - Self.morningHour) / 24 * 360 + 180   // left unwrapped so wedges never split at the top
    }

    /// Angle (from the top, clockwise) at an offset within hour slot `i`.
    private func angle(_ i: Int, _ offset: Double) -> Angle {
        .degrees(degreesFromTop(hourOfDay: hourOfDay(i) + offset))
    }

    private func polar(_ r: CGFloat, _ a: Angle) -> CGSize {
        CGSize(width: r * CGFloat(sin(a.radians)), height: -r * CGFloat(cos(a.radians)))
    }

    private func pick(_ p: CGPoint) {
        let dx = p.x - size / 2, dy = p.y - size / 2
        guard hypot(dx, dy) > inner * 0.35 else { return }
        var deg = atan2(dx, -dy) * 180 / .pi
        if deg < 0 { deg += 360 }
        // Undo degreesFromTop: 180° is 6 am.
        let hod = ((deg - 180) / 360 * 24 + Self.morningHour + 48).truncatingRemainder(dividingBy: 24)
        // The slot whose hour of day is nearest the finger.
        let best = (0..<count).min { a, b in
            circularDistance(hourOfDay(a), hod) < circularDistance(hourOfDay(b), hod)
        }
        if let best, best != selected { selected = best }
    }

    private func circularDistance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 24)
        return min(d, 24 - d)
    }

    /// Follows the phone's 12- or 24-hour setting.
    private static let uses24Hour: Bool =
        DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == false

    private func numeral(_ h: Int) -> String {
        if Self.uses24Hour { return "\(h)" }
        return "\(h % 12 == 0 ? 12 : h % 12)"
    }

    private func wet(_ i: Int) -> Bool {
        guard let h = hours[safe: i] else { return false }
        return h.sky.isWet || h.sky == .snow || h.precipChance >= 0.5
    }

    /// Sunrise and sunset within the next 24 hours, as fractional hours of the day.
    private func sunTimes() -> [Double] {
        var out: [Double] = []
        let horizon = -0.83
        for i in 0..<max(0, min(count, hours.count - 1)) {
            let e0 = SolarPosition.elevation(at: hours[i].date, latitude: latitude, longitude: longitude) - horizon
            let e1 = SolarPosition.elevation(at: hours[i + 1].date, latitude: latitude, longitude: longitude) - horizon
            if (e0 < 0) != (e1 < 0) {
                let frac = e0 / (e0 - e1)
                out.append((hourOfDay(i) + frac).truncatingRemainder(dividingBy: 24))
            }
        }
        return out
    }

    private var accessibilityValue: String {
        guard let h = hours[safe: selected] else { return "" }
        let when = selected == 0 ? "Now" : h.date.hourLabel(in: timeZone)
        return wet(selected) ? "\(when), rain" : when
    }
}

extension DayDial {
    /// Fades the ring in and out at both rims so it melts into the painting.
    fileprivate var featherMask: some View {
        let r = size / 2
        let soft: CGFloat = 5
        return RadialGradient(stops: [
            .init(color: .clear, location: max(0, (inner - 1) / r)),
            .init(color: .white, location: (inner + soft) / r),
            .init(color: .white, location: (outer - soft) / r),
            .init(color: .clear, location: min(1, (outer + 1) / r)),
        ], center: .center, startRadius: 0, endRadius: r)
        .frame(width: size, height: size)
    }
}

/// The ring's whole shape, for the glass base.
private struct Annulus: Shape {
    var inner: CGFloat, outer: CGFloat
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2))
        p.addEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2))
        return p
    }
}

/// One slice of the ring.
private struct Wedge: Shape {
    var start: Angle, end: Angle, inner: CGFloat, outer: CGFloat
    var animatableData: CGFloat {
        get { outer }
        set { outer = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let gap = Angle.degrees(0.9)
        // SwiftUI angles start at 3 o'clock; ours start at 12.
        let a0 = start + gap - .degrees(90), a1 = end - gap - .degrees(90)
        var p = Path()
        p.addArc(center: c, radius: outer, startAngle: a0, endAngle: a1, clockwise: false)
        p.addArc(center: c, radius: inner, startAngle: a1, endAngle: a0, clockwise: true)
        p.closeSubpath()
        return p
    }
}
