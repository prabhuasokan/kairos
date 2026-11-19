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
            LockScreenRain(state: context.state, isStale: context.isStale, metric: context.attributes.metric)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            let st = s.status
            // Once its moment has passed the island speaks about now, never about a time already gone.
            let lvl = context.isStale ? staleLevel(s) : st.level
            let accent = RainPalette.bright[lvl]
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: symbol(s.rain.kind, level: lvl))
                        .font(.title3)
                        .foregroundStyle(accent)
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
                    Text(context.isStale ? staleHeadline(s) : st.headline)
                        .font(.system(.headline, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        if context.isStale {
                            Text("Open Kairos for the next hour.")
                                .font(.system(.footnote, design: .serif).italic())
                                .foregroundStyle(.white.opacity(0.8))
                        } else if !st.detail.isEmpty {
                            Text(st.detail)
                                .font(.system(.footnote, design: .serif).italic())
                                .foregroundStyle(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                        RainBars(rain: s.rain, marker: s.now, now: s.now, spacing: 1, group: s.rain.count > 60 ? 3 : 1)
                            .frame(height: 24)
                            .padding(.horizontal, 4)
                        if !context.isStale { RainButtons(state: s) }
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: symbol(s.rain.kind, level: lvl))
                    .foregroundStyle(accent)
            } compactTrailing: {
                Text(context.isStale ? RainStatus.scale(s.rain.kind)[lvl] : short(s))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent)
            } minimal: {
                Image(systemName: symbol(s.rain.kind, level: lvl))
                    .foregroundStyle(accent)
            }
            .keylineTint(accent)
        }
    }
}

private func symbol(_ k: MinuteRain.Kind, level: Int) -> String {
    if level == 0 { return "sun.max.fill" }
    switch k {
    case .rain: return level >= 4 ? "cloud.heavyrain.fill" : level == 1 ? "cloud.fog.fill" : "cloud.rain.fill"
    case .snow: return "cloud.snow.fill"
    case .sleet: return "cloud.sleet.fill"
    case .hail: return "cloud.hail.fill"
    }
}

/// After the card's moment has passed: what the hour it carries says about right now (dry once
/// the hour has run out).
private func staleLevel(_ s: RainActivityAttributes.ContentState) -> Int {
    let i = s.rain.index(of: Date())
    guard i >= 0, i < s.rain.count else { return 0 }
    return RainStatus.level(s.rain.rates[i])
}

/// "Dry since 5:27, as forecast", or, when the hour simply ran out, a plain prompt.
private func staleHeadline(_ s: RainActivityAttributes.ContentState) -> String {
    if let d = RainStatus.at(s.rain, s.now).dryAt, s.rain.date(at: d) <= Date(), staleLevel(s) == 0 {
        return "Dry since \(RainClock.string(s.rain.date(at: d))), as forecast"
    }
    return staleLevel(s) == 0 ? "Dry now" : "That forecast has run out"
}

/// A few characters for the compact island: "dry 9:52", or what's falling.
private func short(_ s: RainActivityAttributes.ContentState) -> String {
    let st = s.status
    if st.level == 0 { return "Dry" }
    if let d = st.dryAt { return "dry \(s.rain.time(d, short: true))" }
    return RainStatus.scale(s.rain.kind)[st.level]
}

/// The lock screen: rain on glass in the colour of the rain, what it's doing and when that changes,
/// the hour, and three buttons: Now, In 30 min, and a reminder for when it eases or stops.
/// Capped at about 160 points tall; a still picture between updates.
struct LockScreenRain: View {
    let state: RainActivityAttributes.ContentState
    let isStale: Bool
    var metric: Bool = true
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let st = state.status
        let dryAt = RainStatus.at(state.rain, state.now).dryAt.map { state.rain.date(at: $0) }
        // When it's gone stale the rain has stopped (or the hour is over): show the dry glass.
        let lvl = isStale ? 0 : st.level
        let accent = RainPalette.bright[lvl]

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isStale ? staleHeadline(dryAt) : st.headline)
                    .font(.system(size: 21, weight: .regular, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
                // Which moment the card is showing.
                if state.ahead > 0 && !isStale {
                    Text("at \(RainClock.string(state.rain.date(at: state.shown)))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize()
                }
                Image(systemName: symbol(state.rain.kind, level: lvl))
                    .font(.footnote)
                    .foregroundStyle(accent)
            }
            Text(isStale ? "Open Kairos for the next hour." : (st.detail.isEmpty ? " " : st.detail))
                .font(.system(.footnote, design: .serif).italic())
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.top, 1)
                .contentTransition(.opacity)

            RainBars(rain: state.rain, marker: isStale ? nil : state.shown, now: state.now, spacing: 1,
                     group: state.rain.count > 60 ? 3 : 1)
                .frame(height: 22)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .padding(.horizontal, 3)

            if !isStale {
                RainButtons(state: state)
                    .padding(.top, 10)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { glass(lvl) }
    }

    /// The rendered rain on glass for this intensity, darkened behind the words. On the dimmed
    /// always-on screen it gives way to the plain deep colour.
    @ViewBuilder
    private func glass(_ lvl: Int) -> some View {
        let (top, bottom) = RainPalette.deep[lvl]
        ZStack {
            LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            if !dimmed {
                Image(RainPalette.glass[lvl])
                    .resizable()
                    .scaledToFill()
                    .id(lvl)
                    .transition(.opacity)
                // Darker on the left where the words sit, a wash of the rain's colour over all.
                LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0),
                                       .init(color: .black.opacity(0.25), location: 0.75),
                                       .init(color: .black.opacity(0.12), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                top.opacity(0.18)
            }
        }
    }

    private func staleHeadline(_ dryAt: Date?) -> String {
        if let dryAt, dryAt <= Date() { return "Dry since \(RainClock.string(dryAt)), as forecast" }
        return "That hour's over"
    }
}

/// Now · In 30 min, and the reminder: "Eases 10:01" while it's pouring, "Stops 10:09" once it's
/// light, or the reminder already set (tap to cancel).
struct RainButtons: View {
    let state: RainActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 8) {
            // Two halves of one control: which moment the card shows.
            HStack(spacing: 2) {
                Button(intent: ShowRainNowIntent()) { segment("Now", on: state.ahead == 0) }
                Button(intent: ShowRainLaterIntent()) { segment("In 30 min", on: state.ahead > 0) }
            }
            .padding(2)
            .background(Color.white.opacity(0.14), in: .capsule)

            if let r = state.reminderAt, r > state.asOf {
                Button(intent: CancelRainReminderIntent()) {
                    pill("\(state.reminderStops ? "Stops" : "Eases") \(state.rain.time(state.rain.index(of: r), short: true))", icon: "bell.fill",
                         fill: nil)
                }
            } else if let t = state.turn {
                Button(intent: RemindRainTurnIntent()) {
                    pill("\(t.stops ? "Stops" : "Eases") \(state.rain.time(t.at, short: true))", icon: "bell",
                         fill: RainPalette.bright[RainStatus.at(state.rain, state.now).level])
                }
            } else if RainStatus.at(state.rain, state.now).level > 0 {
                // Raining with nothing to wait for this hour: say so, rather than leave a gap.
                Text("No break \(state.rain.span)")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 30)
                    .fixedSize()
            }
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.semibold))
        .shadow(radius: 0)
    }

    private func segment(_ t: String, on: Bool) -> some View {
        Text(t)
            .lineLimit(1)
            .foregroundStyle(on ? Color(red: 0.06, green: 0.07, blue: 0.11) : .white)
            .frame(maxWidth: .infinity, minHeight: 26)
            .padding(.horizontal, 10)
            .background(on ? Color.white.opacity(0.92) : Color.clear, in: .capsule)
    }

    private func pill(_ t: String, icon: String, fill: Color?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(t).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(fill == nil ? Color.white : Color(red: 0.06, green: 0.07, blue: 0.11))
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(fill.map { AnyShapeStyle($0.opacity(0.95)) } ?? AnyShapeStyle(Color.white.opacity(0.16)),
                    in: .capsule)
        .overlay {
            if fill == nil { Capsule().stroke(Color.white.opacity(0.5), lineWidth: 1) }
        }
        .fixedSize()
    }
}
