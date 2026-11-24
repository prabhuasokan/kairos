import SwiftUI
import ActivityKit
import UIKit

/// On the main screen, only when rain falls somewhere in the next hour: what it's doing and when
/// that changes. Tap for the whole hour.
struct RainStrip: View {
    let rain: MinuteRain
    var reminder: PendingReminder? = nil
    var metric: Bool = true
    let action: () -> Void

    var body: some View {
        let now = rain.nowIndex()
        let s = RainStatus.at(rain, now)
        Button(action: action) {
            // Words on top, the hour across the full width beneath, so both have room.
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(s.headline)
                        .font(.system(.title3, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if let reminder {
                        Label(RainClock.string(reminder.at), systemImage: "bell.fill")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .opacity(0.85)
                            .fixedSize()
                            .accessibilityLabel("Reminder set for \(RainClock.string(reminder.at))")
                    }
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.semibold))
                        .opacity(0.6)
                }
                if !s.detail.isEmpty {
                    Text(s.detail)
                        .font(.system(.subheadline, design: .serif).italic())
                        .opacity(0.82)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.top, 2)
                }
                RainBars(rain: rain, now: now, spacing: 1.5)
                    .frame(height: 24)
                    .padding(.top, 10)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
        .accessibilityLabel("\(s.headline). \(s.detail)")
        .accessibilityHint("Shows the rain minute by minute for the next hour")
    }
}

/// The next hour, minute by minute. Drag along it to see what the rain is doing at any minute.
struct RainSheet: View {
    let model: AppModel
    /// The minute being looked at; nil follows now.
    @State private var picked: Int?
    @State private var live = false
    @State private var note: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let rain = model.minuteRain {
                // Redrawn every minute, so "now", the words and the bars keep up with the clock
                // even when the sheet is left open.
                TimelineView(.everyMinute) { _ in content(rain) }
            } else {
                Text("Minute-by-minute rain isn't available here yet.")
                    .font(.system(.title3, design: .serif))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(32)
            }
        }
        .foregroundStyle(.white)
        .task {
            await model.refreshMinutes()
            await model.syncReminder()
            sync()
        }
        .onChange(of: scenePhase) { _, phase in
            // Back from the lock screen: the card may have been ended or brought up to date.
            guard phase == .active else { return }
            Task {
                await model.keepLiveCurrent()
                sync()
            }
        }
    }

    @ViewBuilder
    private func content(_ rain: MinuteRain) -> some View {
        let now = rain.nowIndex()
        let i = max(now, min(picked ?? now, rain.count - 1))
        let s = RainStatus.at(rain, i)
        let atNow = i == now

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(atNow ? "The next hour, minute by minute" : "At \(RainClock.string(rain.date(at: i)))")
                Spacer()
                if !atNow {
                    Button("Back to now") { picked = nil }
                        .fontWeight(.semibold)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.75))
            .frame(height: 22)
            .padding(.bottom, 12)

            Text(s.headline)
                .font(.system(size: 34, weight: .regular, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
            Text(s.detail.isEmpty ? " " : s.detail)
                .font(.system(.title3, design: .serif).italic())
                .foregroundStyle(.white.opacity(0.82))
                .contentTransition(.opacity)
                .padding(.top, 2)

            HStack(alignment: .center, spacing: 12) {
                RainScale(kind: rain.kind, level: s.level)
                Text(s.level == 0 ? "" : model.units.rain(s.rate / 25.4))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(minWidth: 72, alignment: .trailing)
            }
            .padding(.top, 22)

            hour(rain, marker: i, now: now)
                .padding(.top, 26)

            buttons(rain, now: now)
                .padding(.top, 24)

            if let note {
                Label(note, systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .animation(.snappy(duration: 0.2), value: s.headline)
        .sensoryFeedback(.selection, trigger: s.headline)
    }

    private func hour(_ rain: MinuteRain, marker i: Int, now: Int) -> some View {
        VStack(spacing: 8) {
            GeometryReader { g in
                let metric = model.units == .metric
                let gutter = RainBars.gutter(RainBars.allGuides, metric: metric)
                let step = (g.size.width - gutter) / CGFloat(max(rain.count, 1))
                RainBars(rain: rain, marker: i, now: now, guides: RainBars.allGuides, metric: metric)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                        let m = Int((d.location.x / step).rounded(.down))
                        picked = min(max(now, m), rain.count - 1)
                    })
            }
            .frame(height: 78)
            .accessibilityElement()
            .accessibilityLabel("Rain over the next hour")
            .accessibilityValue(RainStatus.at(rain, i).headline)
            .accessibilityAdjustableAction { dir in
                picked = min(max(now, i + (dir == .increment ? 5 : -5)), rain.count - 1)
            }

            HStack {
                // The forecast can start a few minutes back; the white line marks now.
                Text(now == 0 ? "Now" : RainClock.string(rain.start))
                Spacer(minLength: 0)
                Text(RainClock.string(rain.date(at: 20)))
                Spacer(minLength: 0)
                Text(RainClock.string(rain.date(at: 40)))
                Spacer(minLength: 0)
                Text(RainClock.string(rain.end))
            }
            .padding(.trailing, RainBars.gutter(RainBars.allGuides, metric: model.units == .metric))
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.white.opacity(0.6))

            Text("Drag along the hour")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func buttons(_ rain: MinuteRain, now: Int) -> some View {
        let turn = RainStatus.turn(rain, from: now)
        HStack(spacing: 10) {
            if let r = model.reminder {
                pill("I'll tell you at \(RainClock.string(r.at))", systemImage: "bell.fill", filled: false) {
                    Task { await model.cancelReminder() }
                }
            } else if let turn {
                pill(turn.stops ? "Tell me when it stops" : "Tell me when it eases", filled: true) {
                    Task { await remind(rain, turn: turn) }
                }
            } else if rain.isWet(now) {
                Text("No break this hour")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            if live {
                pill("On lock screen", systemImage: "checkmark", filled: false) {
                    Task { await RainLive.end(); live = false; note = nil }
                }
            } else if rain.isWorthMentioning(from: now) {
                pill("Show on lock screen", filled: false) {
                    Task { await showLive(rain) }
                }
            }
        }
    }

    private func pill(_ title: String, systemImage: String? = nil, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(filled ? Color.black : Color.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(filled ? AnyShapeStyle(Color.white.opacity(0.92)) : AnyShapeStyle(Color.white.opacity(0.12)),
                        in: .capsule)
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func remind(_ rain: MinuteRain, turn: RainTurn) async {
        guard await RainReminder.allowed() else {
            note = "Turn on notifications for Kairos to be told"
            return
        }
        await model.setReminder(turn, in: rain)
    }

    private func showLive(_ rain: MinuteRain) async {
        await RainLive.end()
        let state = RainActivityAttributes.ContentState(rain: model.threeHourRain ?? rain, asOf: Date(),
                                                        reminderAt: model.reminder?.at,
                                                        reminderStops: model.reminder?.stops ?? true)
        do {
            _ = try Activity.request(attributes: RainActivityAttributes(place: model.forecast?.place ?? "",
                                                                                metric: model.units == .metric),
                                     content: ActivityContent(state: state, staleDate: RainLive.staleDate(state)))
            live = true
            note = "On your lock screen for the next three hours, or until it clears"
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "demoIslandCycle") { Task { await IslandCycle.run() } }
            #endif
            // So the reminder button on the lock screen can ring.
            _ = await RainReminder.allowed()
        } catch {
            note = nil
            NSLog("Kairos: couldn't put the rain on the lock screen. %@", "\(error)")
        }
    }

    private func sync() {
        guard let a = RainLive.current else {
            if live { note = nil }       // the card was ended while we were away
            live = false
            return
        }
        let st = a.content.state
        if st.rain.end < Date() { Task { await RainLive.end() }; live = false; return }
        live = true
        // Opening the app is a chance to bring the lock screen up to date, reminder included.
        let fresh = model.threeHourRain
        let reminder = model.reminder
        Task {
            await RainLive.update {
                if let fresh, fresh.start > st.rain.start { $0.rain = fresh }
                $0.reminderAt = reminder?.at
                $0.reminderStops = reminder?.stops ?? true
            }
        }
    }
}

#if DEBUG
/// Filming only (`-demoIslandCycle YES`): once the rain is on the lock screen, step the live card
/// through every mood — pouring, rain, drizzle, mist, dry — so the Dynamic Island can be filmed
/// changing. Keeps running briefly after you leave the app.
enum IslandCycle {
    @MainActor static func run() async {
        let app = UIApplication.shared
        let task = app.beginBackgroundTask(withName: "island-cycle") {}
        try? await Task.sleep(for: .seconds(2.5))        // time to go to the home screen
        for _ in 0..<1 {
            for rate in [11.0, 4.0, 1.2, 0.2, 0.0] {
                await RainLive.update { st in
                    st.rain = MinuteRain(start: Date().addingTimeInterval(-20), rates: Array(repeating: rate, count: 180),
                                         kind: .rain, exact: 60)
                    st.ahead = 0
                    st.reminderAt = nil
                }
                try? await Task.sleep(for: .seconds(2.4))   // long enough for the island to settle and be read
            }
        }
        app.endBackgroundTask(task)
    }
}
#endif
