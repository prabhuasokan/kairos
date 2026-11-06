import SwiftUI

/// 24 hours as a strip of bars, each one an hour's Feel. Drag across to travel in time.
struct HourScrubber: View {
    let hours: [HourSample]
    let readings: [FeelReading]
    @Binding var selected: Int

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let n = max(1, readings.count)
                let feels = readings.map(\.feelF)
                let lo = Double(feels.min() ?? 0), hi = Double(feels.max() ?? 1)
                let span = max(6, hi - lo)

                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(readings.enumerated()), id: \.offset) { i, r in
                        let frac = (Double(r.feelF) - lo) / span
                        VStack(spacing: 4) {
                            Circle()
                                .fill(.white.opacity(wet(i) ? 0.8 : 0))
                                .frame(width: 3, height: 3)
                            Capsule()
                                .fill(.white.opacity(i == selected ? 1 : i < selected ? 0.5 : 0.28))
                                .frame(height: 8 + 30 * frac)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let i = Int((v.location.x / geo.size.width) * CGFloat(n))
                    selected = min(n - 1, max(0, i))
                })
            }
            .frame(height: 46)

            HStack {
                Text("Now")
                Spacer()
                Text(label(at: hours.count / 2))
                Spacer()
                Text(label(at: hours.count - 1))
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityElement()
        .accessibilityLabel("Hour")
        .accessibilityValue(selected == 0 ? "Now" : label(at: selected))
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: selected = min(readings.count - 1, selected + 1)
            case .decrement: selected = max(0, selected - 1)
            @unknown default: break
            }
        }
    }

    private func wet(_ i: Int) -> Bool {
        guard let h = hours[safe: i] else { return false }
        return h.sky.isWet || h.precipChance >= 0.5
    }

    private func label(at i: Int) -> String { hours[safe: i]?.date.hourLabel ?? "" }
}
