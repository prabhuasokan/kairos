import SwiftUI
import ActivityKit

/// On the main screen, only when rain falls somewhere in the next hour: what it's doing and when
/// that changes. Tap for the whole hour.
struct RainStrip: View {
    let rain: MinuteRain
    let action: () -> Void

    var body: some View {
        let now = rain.nowIndex()
        let s = RainStatus.at(rain, now)
        Button(action: action) {
            HStack(spacing: 14) {
                RainBars(rain: rain, now: now, spacing: 1)
                    .frame(width: 84, height: 24)
                    .padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.headline)
                        .font(.system(.headline, design: .serif))
                    if !s.detail.isEmpty {
                        Text(s.detail)
                            .font(.caption)
                            .opacity(0.75)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up")
                    .font(.caption.weight(.semibold))
                    .opacity(0.6)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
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
    @State private var reminderAt: Date?
    @State private var live = false
    @State private var note: String?

    var body: some View {
        Group {
            if let rain = model.minuteRain {
                content(rain)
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
            sync()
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
                let step = g.size.width / CGFloat(max(rain.count, 1))
                RainBars(rain: rain, marker: i, now: now)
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
                Text("Now")
                Spacer(minLength: 0)
                Text(RainClock.string(rain.date(at: 20)))
                Spacer(minLength: 0)
                Text(RainClock.string(rain.date(at: 40)))
                Spacer(minLength: 0)
                Text(RainClock.string(rain.end))
            }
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
        let dry = RainStatus.dryStart(rain, from: now)
        HStack(spacing: 10) {
            if let reminderAt {
                pill("I'll tell you at \(RainClock.string(reminderAt))", systemImage: "bell.fill", filled: false) {
                    DryReminder.cancel()
                    self.reminderAt = nil
                    Task { await RainLive.update { $0.reminderAt = nil } }
                }
            } else if let dry, dry > now, rain.isWet(now) || rain.hasRain(from: now) {
                pill("Tell me when it's dry", filled: true) {
                    Task { await remind(rain, at: dry) }
                }
            }
            if live {
                pill("On lock screen", systemImage: "checkmark", filled: false) {
                    Task { await RainLive.end(); live = false; note = nil }
                }
            } else {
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

    private func remind(_ rain: MinuteRain, at dry: Int) async {
        guard await DryReminder.allowed() else {
            note = "Turn on notifications for Kairos to be told"
            return
        }
        reminderAt = await DryReminder.schedule(rain: rain, at: dry)
        let at = reminderAt
        await RainLive.update { $0.reminderAt = at }
    }

    private func showLive(_ rain: MinuteRain) async {
        await RainLive.end()
        let state = RainActivityAttributes.ContentState(rain: rain, asOf: Date(), reminderAt: reminderAt)
        do {
            _ = try Activity.request(attributes: RainActivityAttributes(place: model.forecast?.place ?? ""),
                                     content: ActivityContent(state: state, staleDate: RainLive.staleDate(state)))
            live = true
            note = "On your lock screen until it clears or the hour ends"
            // So "Tell me when it's dry" on the lock screen can ring.
            _ = await DryReminder.allowed()
        } catch {
            note = nil
            NSLog("Kairos: couldn't put the rain on the lock screen. %@", "\(error)")
        }
    }

    private func sync() {
        guard let a = RainLive.current else { live = false; return }
        let st = a.content.state
        if st.rain.end < Date() { Task { await RainLive.end() }; live = false; return }
        live = true
        reminderAt = st.reminderAt.flatMap { $0 > Date() ? $0 : nil }
        // Opening the app is a chance to bring the lock screen up to date.
        if let fresh = model.minuteRain, fresh.start > st.rain.start {
            Task { await RainLive.update { $0.rain = fresh } }
        }
    }
}
