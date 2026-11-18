import Foundation
import ActivityKit
import AppIntents
import UserNotifications

/// The next hour of rain on the lock screen. The whole hour travels with it, so it can say what
/// the rain is doing without the network or a server.
struct RainActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var rain: MinuteRain
        /// When this was last brought up to date. Everything on screen is said as of then, in
        /// clock times, so it stays true between updates.
        var asOf: Date
        /// When "Tell me when it's dry" will ring.
        var reminderAt: Date?

        var now: Int { rain.nowIndex(asOf) }
        var status: RainStatus { RainStatus.at(rain, now) }
    }

    /// Where it's for, as the app shows it ("Sunnyvale").
    var place: String
}

/// Changes to the running activity. Called from the lock-screen button (in the app's process)
/// and from the app itself.
enum RainLive {
    static var current: Activity<RainActivityAttributes>? {
        Activity<RainActivityAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    /// It goes stale when it's dry (the news is over) or the hour runs out.
    static func staleDate(_ s: RainActivityAttributes.ContentState) -> Date {
        s.status.dryAt.map { max(s.rain.date(at: $0), s.asOf.addingTimeInterval(60)) } ?? s.rain.end
    }

    static func update(_ change: (inout RainActivityAttributes.ContentState) async -> Void) async {
        guard let a = current else { return }
        var s = a.content.state
        await change(&s)
        s.asOf = Date()
        await a.update(ActivityContent(state: s, staleDate: staleDate(s)))
    }

    static func remindWhenDry() async {
        await update { s in
            let now = s.rain.nowIndex()
            guard let dry = RainStatus.dryStart(s.rain, from: now) else { return }
            s.reminderAt = await DryReminder.schedule(rain: s.rain, at: dry)
        }
    }

    static func cancelReminder() async {
        DryReminder.cancel()
        await update { s in s.reminderAt = nil }
    }

    static func end() async {
        for a in Activity<RainActivityAttributes>.activities {
            await a.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// "Dry now": one local notification at the start of the dry spell.
enum DryReminder {
    static let id = "rain-dry"

    /// Schedules it and returns when it will ring, or nil when it can't (past, or not allowed).
    @discardableResult
    static func schedule(rain: MinuteRain, at dry: Int) async -> Date? {
        let at = rain.date(at: dry)
        guard at.timeIntervalSinceNow > 20 else { cancel(); return nil }
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return nil }
        let back = (dry..<rain.count).first { rain.isWet($0) }
        let content = UNMutableNotificationContent()
        content.title = rain.kind == .rain ? "The rain's stopped" : "It's stopped"
        content.body = back.map { "Dry now, until about \(RainClock.string(rain.date(at: $0)))." }
            ?? "Dry now, for at least the rest of the hour."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: at.timeIntervalSinceNow, repeats: false)
        cancel()
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        return at
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// Asks once, the first time a reminder is wanted. Only from the app.
    static func allowed() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
    }
}

// MARK: Lock-screen buttons

struct RemindWhenDryIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Tell me when it's dry"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await RainLive.remindWhenDry()
        return .result()
    }
}

struct CancelDryReminderIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Don't tell me"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await RainLive.cancelReminder()
        return .result()
    }
}
