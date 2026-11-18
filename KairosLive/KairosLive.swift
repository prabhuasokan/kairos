import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main
struct KairosLiveBundle: WidgetBundle {
    var body: some Widget {
        RainLiveActivity()
    }
}

/// The next hour of rain on the lock screen and in the Dynamic Island. Everything is said in clock
/// times as of the last update, so it stays true until the rain changes.
struct RainLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RainActivityAttributes.self) { context in
            LockScreenRain(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.62))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            let st = s.status
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: symbol(s.rain.kind))
                        .font(.title3)
                        .foregroundStyle(RainBars.tint)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.place)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(st.headline)
                        .font(.system(.headline, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        if !st.detail.isEmpty {
                            Text(st.detail)
                                .font(.system(.footnote, design: .serif).italic())
                                .foregroundStyle(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                        RainBars(rain: s.rain, marker: s.now, now: s.now, spacing: 1)
                            .frame(height: 24)
                            .padding(.horizontal, 4)
                        DryButton(state: s)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: symbol(s.rain.kind))
                    .foregroundStyle(RainBars.tint)
            } compactTrailing: {
                Text(short(s))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
            } minimal: {
                Image(systemName: symbol(s.rain.kind))
                    .foregroundStyle(RainBars.tint)
            }
            .keylineTint(RainBars.tint)
        }
    }
}

private func symbol(_ k: MinuteRain.Kind) -> String {
    switch k {
    case .rain: "cloud.rain.fill"
    case .snow: "cloud.snow.fill"
    case .sleet: "cloud.sleet.fill"
    case .hail: "cloud.hail.fill"
    }
}

/// A few characters for the compact island: "dry 9:52", or what's falling.
private func short(_ s: RainActivityAttributes.ContentState) -> String {
    let st = s.status
    if st.level == 0 { return "Dry" }
    if let d = st.dryAt { return "dry \(RainClock.string(s.rain.date(at: d)))" }
    return RainStatus.scale(s.rain.kind)[st.level]
}

/// The lock screen: what the rain is doing, when that changes, the hour, one button.
/// Live Activities are capped at 160 points tall, so every line earns its place.
struct LockScreenRain: View {
    let state: RainActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let st = state.status
        let dryAt = st.dryAt.map { state.rain.date(at: $0) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isStale ? staleHeadline(dryAt) : st.headline)
                    .font(.system(size: 21, weight: .regular, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: symbol(state.rain.kind))
                    .font(.footnote)
                    .foregroundStyle(RainBars.tint)
            }
            Text(isStale ? "Open Kairos for the next hour." : (st.detail.isEmpty ? " " : st.detail))
                .font(.system(.footnote, design: .serif).italic())
                .foregroundStyle(.white.opacity(0.82))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.top, 1)

            RainBars(rain: state.rain, marker: isStale ? nil : state.now, now: state.now, spacing: 1)
                .frame(height: 22)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .padding(.horizontal, 3)

            if !isStale {
                DryButton(state: state)
                    .padding(.top, 10)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func staleHeadline(_ dryAt: Date?) -> String {
        if let dryAt, dryAt <= Date() { return "Dry since \(RainClock.string(dryAt)), as forecast" }
        return "That hour's over"
    }
}

/// "Tell me when it's dry", or the reminder already set (tap to cancel). Nothing when there's no
/// dry spell to wait for.
struct DryButton: View {
    let state: RainActivityAttributes.ContentState

    var body: some View {
        let st = state.status
        if let r = state.reminderAt {
            Button(intent: CancelDryReminderIntent()) {
                label("I'll tell you at \(RainClock.string(r))", systemImage: "bell.fill", filled: false)
            }
            .buttonStyle(.plain)
        } else if st.level > 0, let d = st.dryAt {
            Button(intent: RemindWhenDryIntent()) {
                label("Tell me when it's dry · \(RainClock.string(state.rain.date(at: d)))", filled: true)
            }
            .buttonStyle(.plain)
        }
    }

    private func label(_ t: String, systemImage: String? = nil, filled: Bool) -> some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage) }
            Text(t)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(filled ? Color.black : Color.white)
        .frame(maxWidth: .infinity, minHeight: 30)
        .background(filled ? Color.white.opacity(0.92) : Color.white.opacity(0.14), in: .capsule)
    }
}
