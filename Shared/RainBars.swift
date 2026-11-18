import SwiftUI

/// An hour of rain as sixty thin bars. A marker shows the minute being described; minutes
/// already gone are dimmed.
/// Used by the app's strip and sheet and by the lock screen.
struct RainBars: View {
    let rain: MinuteRain
    /// The minute being described (now, or wherever you've dragged to).
    var marker: Int? = nil
    /// Minutes before this one are in the past.
    var now: Int = 0
    var spacing: CGFloat = 1.5

    static let tint = Color(red: 0.56, green: 0.71, blue: 1.0)

    var body: some View {
        GeometryReader { g in
            let n = max(rain.count, 1)
            let bar = max(1, (g.size.width - spacing * CGFloat(n - 1)) / CGFloat(n))
            let step = bar + spacing
            ZStack(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(rain.rates.indices, id: \.self) { i in
                        let r = rain.rates[i]
                        RoundedRectangle(cornerRadius: min(1.5, bar / 2))
                            .fill(r >= MinuteRain.dryBelow ? Self.tint : Color.white.opacity(0.28))
                            .opacity(i < now ? 0.3 : 1)
                            .frame(width: bar, height: Self.height(r, of: g.size.height))
                    }
                }
                if let marker {
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 2.5, height: g.size.height + 8)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .offset(x: CGFloat(marker) * step + bar / 2 - 1.25, y: 4)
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
                    Capsule().fill(RainBars.tint.opacity(0.9))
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
