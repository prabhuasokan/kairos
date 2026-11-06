import SwiftUI

/// The next 24 hours as a ring. Noon at the top, midnight at the bottom, so the top half is day
/// and the bottom half is night, and the sun travels around it the way it crosses the sky.
/// Each slice is tinted with that hour's painting. Drag around it or tap a slice to choose an hour.
struct DayDial: View {
    let hours: [HourSample]
    /// One color per hour, sampled from the painting that hour shows.
    let colors: [Color]
    let latitude: Double
    let longitude: Double
    @Binding var selected: Int
    var size: CGFloat = 176

    private var count: Int { min(24, hours.count) }
    private var outer: CGFloat { size / 2 - 10 }
    private var inner: CGFloat { outer * 0.6 }

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let on = i == selected
                Wedge(start: angle(i, -0.5), end: angle(i, 0.5),
                      inner: inner, outer: on ? outer + 5 : outer)
                    .fill(colors[safe: i] ?? .gray)
                    .opacity(on ? 1 : 0.82)
                    .overlay {
                        if i == 0 {   // "now" gets a bright edge
                            Wedge(start: angle(i, -0.5), end: angle(i, 0.5), inner: inner, outer: on ? outer + 5 : outer)
                                .stroke(.white.opacity(0.95), lineWidth: 1.5)
                        }
                    }
                if wet(i) {
                    Circle().fill(Color(red: 0.82, green: 0.9, blue: 1))
                        .frame(width: 3.5, height: 3.5)
                        .offset(polar(outer + 7, angle(i, 0)))
                }
            }

            ForEach(sunTimes(), id: \.self) { h in
                Capsule().fill(Color(red: 0.97, green: 0.83, blue: 0.56))
                    .frame(width: 2, height: outer - inner + 8)
                    .offset(y: -(inner + outer) / 2)
                    .rotationEffect(.degrees(degreesFromTop(hourOfDay: h)))
            }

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
            Text(selected == 0 ? "Now" : (h?.date.hourLabel ?? ""))
                .font(.system(size: 22, weight: .regular, design: .serif))
                .contentTransition(.opacity)
            if let h, selected != 0, !Calendar.current.isDateInToday(h.date) {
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

    // MARK: Geometry

    private func hourOfDay(_ i: Int) -> Double {
        guard let d = hours[safe: i]?.date else { return 0 }
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
    }

    private func degreesFromTop(hourOfDay h: Double) -> Double { (h - 12) / 24 * 360 }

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
        let hod = (deg / 360 * 24 + 12).truncatingRemainder(dividingBy: 24)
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
        let when = selected == 0 ? "Now" : h.date.hourLabel
        return wet(selected) ? "\(when), rain" : when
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
