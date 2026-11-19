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
        /// Minutes ahead of now the card is showing: 0 (Now) or 30 (In 30 min).
        var ahead: Int = 0
        /// When the reminder will ring, and whether it's for the rain stopping or easing.
        var reminderAt: Date?
        var reminderStops: Bool = true

        var now: Int { rain.nowIndex(asOf) }
        /// The minute the card is describing.
        var shown: Int { min(now + ahead, max(0, rain.count - 1)) }
        var status: RainStatus { RainStatus.at(rain, shown) }
        /// What a reminder would be for, from now.
        var turn: RainTurn? { RainStatus.turn(rain, from: now) }

        init(rain: MinuteRain, asOf: Date, ahead: Int = 0, reminderAt: Date? = nil, reminderStops: Bool = true) {
            self.rain = rain
            self.asOf = asOf
            self.ahead = ahead
            self.reminderAt = reminderAt
            self.reminderStops = reminderStops
        }

        /// Tolerant of a card started by an earlier build, which won't have the newer fields.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            rain = try c.decode(MinuteRain.self, forKey: .rain)
            asOf = try c.decode(Date.self, forKey: .asOf)
            ahead = try c.decodeIfPresent(Int.self, forKey: .ahead) ?? 0
            reminderAt = try c.decodeIfPresent(Date.self, forKey: .reminderAt)
            reminderStops = try c.decodeIfPresent(Bool.self, forKey: .reminderStops) ?? true
        }
    }

    /// Where it's for, as the app shows it ("Sunnyvale").
    var place: String
    /// mm/h on the guide lines, or in/h for imperial (follows the app's °F/°C setting).
    var metric: Bool = true

    init(place: String, metric: Bool) {
        self.place = place
        self.metric = metric
    }

    /// Tolerant of a card started by an earlier build, which won't have the newer fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        place = try c.decode(String.self, forKey: .place)
        metric = try c.decodeIfPresent(Bool.self, forKey: .metric) ?? true
    }
}

/// Changes to the running activity. Called from the lock-screen buttons (in the app's process)
/// and from the app itself.
enum RainLive {
    static let later = 30

    static var current: Activity<RainActivityAttributes>? {
        Activity<RainActivityAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    /// It goes stale when it's dry (the news is over) or the hour runs out.
    static func staleDate(_ s: RainActivityAttributes.ContentState) -> Date {
        RainStatus.at(s.rain, s.now).dryAt.map { max(s.rain.date(at: $0), s.asOf.addingTimeInterval(60)) } ?? s.rain.end
    }

    static func update(_ change: (inout RainActivityAttributes.ContentState) async -> Void) async {
        guard let a = current else { return }
        var s = a.content.state
        await change(&s)
        s.asOf = Date()
        await a.update(ActivityContent(state: s, staleDate: staleDate(s)))
    }

    static func show(ahead minutes: Int) async {
        await update { $0.ahead = minutes }
    }

    static func remind() async {
        await update { s in
            guard let t = RainStatus.turn(s.rain, from: s.rain.nowIndex()) else { return }
            s.reminderAt = await RainReminder.schedule(rain: s.rain, turn: t)
            s.reminderStops = t.stops
        }
    }

    static func cancelReminder() async {
        RainReminder.cancel()
        await update { s in s.reminderAt = nil }
    }

    static func end() async {
        for a in Activity<RainActivityAttributes>.activities {
            await a.end(nil, dismissalPolicy: .immediate)
        }
    }
}

struct PendingReminder: Hashable {
    let at: Date
    let stops: Bool
}

/// One local notification when the rain eases or stops.
enum RainReminder {
    static let id = "rain-turn"

    /// Schedules it and returns when it will ring, or nil when it can't (past, or not allowed).
    @discardableResult
    static func schedule(rain: MinuteRain, turn: RainTurn) async -> Date? {
        let at = rain.date(at: turn.at)
        guard at.timeIntervalSinceNow > 20 else { cancel(); return nil }
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return nil }
        let clock = RainClock.string
        let content = UNMutableNotificationContent()
        if turn.stops {
            let back = (turn.at..<rain.count).first { rain.isWet($0) }
            content.title = rain.kind == .rain ? "The rain's stopped" : "It's stopped"
            content.body = back.map { "Dry now, until about \(clock(rain.date(at: $0)))." }
                ?? "Dry now, for at least the rest of the hour."
        } else {
            let dry = RainStatus.dryStart(rain, from: turn.at)
            content.title = rain.kind == .rain ? "Easing to drizzle" : "Easing off"
            content.body = dry.map { "Light enough to step out. Dry by \(clock(rain.date(at: $0)))." }
                ?? "Light enough to step out."
        }
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["stops": turn.stops]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: at.timeIntervalSinceNow, repeats: false)
        cancel()
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        return at
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id, "rain-dry"])
    }

    /// The reminder iOS is holding, if any. iOS keeps it when the app is killed, so this, not the
    /// app's memory, is what the screen shows.
    static func pending() async -> PendingReminder? {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        guard let r = requests.first(where: { $0.identifier == id }),
              let at = (r.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate(),
              at > Date() else { return nil }
        return PendingReminder(at: at, stops: r.content.userInfo["stops"] as? Bool ?? true)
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

struct ShowRainNowIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Now"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await RainLive.show(ahead: 0)
        return .result()
    }
}

struct ShowRainLaterIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "In 30 minutes"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await RainLive.show(ahead: RainLive.later)
        return .result()
    }
}

struct RemindRainTurnIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Tell me when it eases or stops"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await RainLive.remind()
        return .result()
    }
}

struct CancelRainReminderIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Don't tell me"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult {
        await RainLive.cancelReminder()
        return .result()
    }
}
