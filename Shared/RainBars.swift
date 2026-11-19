import SwiftUI

/// The colours of the rain: gold dry, grey mist, sky drizzle, blue rain, indigo pouring.
/// Bright tones for bars and accents; deep tones for the card behind them.
enum RainPalette {
    static let bright: [Color] = [rgb(0xF2C978), rgb(0xC9CFD8), rgb(0x8FC8F5), rgb(0x5C8DFF), rgb(0x8B7BFF)]
    static let deep: [(Color, Color)] = [(rgb(0x3A2810), rgb(0x6E4B1C)), (rgb(0x24272D), rgb(0x3A3F48)),
                                         (rgb(0x0F2236), rgb(0x1D4466)), (rgb(0x101C45), rgb(0x22388A)),
                                         (rgb(0x17123A), rgb(0x33277A))]
    /// The rendered rain-on-glass still for each level (in the KairosLive extension).
    static let glass = ["glass-dry", "glass-mist", "glass-drizzle", "glass-rain", "glass-pouring"]

    /// A colour that slides between levels with the rate, so the bars read as one ombré.
    static func color(_ mmPerHour: Double) -> Color {
        guard mmPerHour >= MinuteRain.dryBelow else { return bright[0] }
        let stops: [(Double, Int)] = [(0.05, 1), (0.5, 2), (2.5, 3), (7.6, 4)]
        for k in 0..<stops.count - 1 where mmPerHour <= stops[k + 1].0 {
            let t = (log(mmPerHour) - log(stops[k].0)) / (log(stops[k + 1].0) - log(stops[k].0))
            return blend(bright[stops[k].1], bright[stops[k + 1].1], t)
        }
        return bright[4]
    }

    private static func rgb(_ v: Int) -> Color {
        Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }

    private static func blend(_ a: Color, _ b: Color, _ t: Double) -> Color {
        let x = a.resolve(in: EnvironmentValues()), y = b.resolve(in: EnvironmentValues())
        let f = Float(min(max(t, 0), 1))
        return Color(red: Double(x.red + (y.red - x.red) * f), green: Double(x.green + (y.green - x.green) * f),
                     blue: Double(x.blue + (y.blue - x.blue) * f))
    }
}

/// Rain as thin bars, one per minute (or per few minutes for a longer span). A marker shows the
/// minute being described; minutes already gone are dimmed; faint ticks mark each hour.
/// Used by the app's strip and sheet and by the lock screen.
struct RainBars: View {
    let rain: MinuteRain
    /// The minute being described (now, or wherever you've dragged to).
    var marker: Int? = nil
    /// Minutes before this one are in the past.
    var now: Int = 0
    var spacing: CGFloat = 1.5
    /// Minutes per bar: 1 for an hour, 3 for the lock screen's three hours.
    var group: Int = 1
    /// Rates (mm per hour) to draw faint guide lines at, labelled in a narrow gutter on the right.
    /// The scale's own steps: 0.5 drizzle, 2.5 rain, 7.6 pouring.
    var guides: [Double] = []
    /// mm/h, or in/h for imperial.
    var metric: Bool = true

    static let tint = Color(red: 0.56, green: 0.71, blue: 1.0)
    /// Where the words change: drizzle, rain, pouring.
    static let allGuides: [Double] = [0.5, 2.5, 7.6]
    /// Two lines for small sizes, where three would crowd.
    static let compactGuides: [Double] = [0.5, 7.6]

    /// The width the guide labels take, so callers can map a touch to a minute.
    static func gutter(_ guides: [Double], metric: Bool) -> CGFloat {
        guides.isEmpty ? 0 : 50
    }

    /// "0.5", "2.5", "7.6 mm/h" — or "0.02", "0.1", "0.3 in/h". The unit rides on the top line only.
    static func label(_ r: Double, metric: Bool, unit: Bool) -> String {
        let n: String
        if metric {
            n = r < 1 ? String(format: "%.1f", r) : (r == r.rounded() ? "\(Int(r))" : String(format: "%.1f", r))
        } else {
            let inches = r / 25.4
            n = inches < 0.05 ? String(format: "%.2f", inches) : String(format: "%.1f", inches)
        }
        return unit ? "\(n) \(metric ? "mm/hr" : "in/hr")" : n
    }

    var body: some View {
        // Each bar shows the heaviest minute it covers, so a short burst still shows.
        let values: [Double] = group <= 1 ? rain.rates : stride(from: 0, to: rain.count, by: group).map {
            rain.rates[$0..<min(rain.count, $0 + group)].max() ?? 0
        }
        GeometryReader { g in
            let gutter = Self.gutter(guides, metric: metric)
            let w = max(1, g.size.width - gutter)
            let h = g.size.height
            // The bars always fit the width: in a small space the gaps shrink with the bars.
            let n = max(values.count, 1)
            let step = w / CGFloat(n)
            let gap = min(spacing, step * 0.4)
            let bar = step - gap
            let g1 = max(group, 1)
            let small = h < 40
            ZStack(alignment: .topLeading) {
                // Guide lines first, so the bars sit over them.
                ForEach(guides, id: \.self) { r in
                    let y = h - Self.height(r, of: h)
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: w, y: y))
                    }
                    .stroke(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 0.75, dash: [2, 3]))
                    Text(Self.label(r, metric: metric, unit: r == guides.last))
                        .font(.system(size: small ? 7.5 : 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: gutter - 4, alignment: .trailing)
                        .position(x: w + 4 + (gutter - 4) / 2, y: y)
                }

                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(values.indices, id: \.self) { i in
                        let r = values[i]
                        RoundedRectangle(cornerRadius: min(1.5, bar / 2))
                            .fill(r >= MinuteRain.dryBelow ? RainPalette.color(r) : Color.white.opacity(0.28))
                            .opacity(i < now / g1 ? 0.3 : 1)
                            .frame(width: bar, height: Self.height(r, of: h))
                    }
                }
                .frame(width: w, height: h, alignment: .bottomLeading)

                // Hour ticks, only when the bars span more than an hour.
                if rain.count > 60 {
                    ForEach(Array(stride(from: 60, to: rain.count, by: 60)), id: \.self) { m in
                        Rectangle()
                            .fill(Color.white.opacity(0.35))
                            .frame(width: 1, height: h + 4)
                            .offset(x: CGFloat(m / g1) * step - gap / 2, y: -2)
                    }
                }
                if let marker {
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 2.5, height: h + 8)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .offset(x: CGFloat(marker / g1) * step + bar / 2 - 1.25, y: -4)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Gentle rain still shows; a downpour fills the height. Dry minutes are a hairline.
    static func height(_ r: Double, of h: CGFloat) -> CGFloat {
        guard r >= MinuteRain.dryBelow else { return 1.5 }
        return h * CGFloat(0.14 + 0.86 * min(1, (r / 10).squareRoot()))
    }
}

/// Dry · Mist · Drizzle · Rain · Pouring, with a dot at the minute being described.
struct RainScale: View {
    let kind: MinuteRain.Kind
    let level: Int

    var body: some View {
        let words = RainStatus.scale(kind)
        VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22)).frame(height: 4)
                    Capsule().fill(RainPalette.bright[max(level, 0)].opacity(0.9))
                        .frame(width: g.size.width * CGFloat(level) / 4, height: 4)
                    Circle().fill(.white).frame(width: 12, height: 12)
                        .offset(x: g.size.width * CGFloat(level) / 4 - 6)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 12)
            HStack {
                ForEach(words.indices, id: \.self) { i in
                    Text(words[i])
                        .font(.caption2.weight(i == level ? .semibold : .regular))
                        .opacity(i == level ? 1 : 0.55)
                    if i < words.count - 1 { Spacer(minLength: 0) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words[level])
    }
}
