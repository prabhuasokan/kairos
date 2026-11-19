import Foundation

/// The next hour of rain, minute by minute. Small enough to ride inside a Live Activity, so the
/// lock screen can say what the rain is doing without the network.
/// Shared by the app and the KairosLive extension; Foundation only.
struct MinuteRain: Codable, Hashable {
    /// The first minute.
    var start: Date
    /// Millimetres per hour for each minute. Minutes the forecast gives under a 30% chance are
    /// already zero, so everything downstream can trust the numbers as they are.
    var rates: [Double]
    var kind: Kind = .rain
    /// How many of the minutes are known to the minute. Past that (on the lock screen's three
    /// hours) the series comes from the hourly forecast, and times are said as "about 1:00".
    var exact: Int? = nil

    enum Kind: String, Codable, Hashable { case rain, snow, sleet, hail }

    static let dryBelow = 0.05

    var count: Int { rates.count }
    var end: Date { date(at: count) }
    func isWet(_ i: Int) -> Bool { rates[i] >= Self.dryBelow }
    func hasRain(from i: Int = 0) -> Bool { (max(0, i)..<count).contains { isWet($0) } }
    /// Rain worth a line on the screen: at least drizzle at some point, or a few minutes of mist.
    /// A trace of mist for a minute or two isn't news.
    func isWorthMentioning(from i: Int = 0) -> Bool {
        let rest = rates[min(max(0, i), count)...]
        return rest.contains { $0 >= 0.5 } || rest.filter { $0 >= Self.dryBelow }.count >= 3
    }

    func date(at i: Int) -> Date { start.addingTimeInterval(Double(i) * 60) }

    /// "11:45" within the minute-by-minute part; "about 1:00" (or "~1:00" when short) after it.
    func time(_ i: Int, short: Bool = false) -> String {
        let c = RainClock.string(date(at: i))
        return i < (exact ?? count) ? c : (short ? "~\(c)" : "about \(c)")
    }
    /// "this hour", or "for 3 hours" on the lock screen.
    var span: String { count <= 60 ? "this hour" : "for \(Int((Double(count) / 60).rounded())) hours" }
    /// "for the rest of the hour", or "through 1:57".
    var toTheEnd: String { count <= 60 ? "for the rest of the hour" : "through \(RainClock.string(end))" }
    /// Which minute a moment falls in (may be negative or past the end).
    func index(of d: Date) -> Int { Int((d.timeIntervalSince(start) / 60).rounded(.down)) }
    /// The minute it is now, kept inside the hour.
    func nowIndex(_ now: Date = Date()) -> Int { min(max(0, index(of: now)), max(0, count - 1)) }
}

/// What the rain is doing at a minute and when that changes, in plain words.
/// "Pouring until 9:46" / "Then drizzle, dry by 9:52."
struct RainStatus: Hashable {
    let headline: String
    let detail: String
    /// 0 Dry, 1 Mist, 2 Drizzle, 3 Rain, 4 Pouring (or the snow equivalents).
    let level: Int
    /// mm per hour at that minute.
    let rate: Double
    /// When a dry spell starts, from that minute on. Nil when there is none this hour.
    let dryAt: Int?

    /// A break shorter than this isn't "dry" — it's a pause.
    static let dryStretch = 10

    static func scale(_ kind: MinuteRain.Kind) -> [String] {
        kind == .rain ? ["Dry", "Mist", "Drizzle", "Rain", "Pouring"]
                      : ["Dry", "Flurries", "Light snow", "Snow", "Heavy snow"]
    }

    /// The same words mid-sentence: "Then drizzle", "Then heavy rain".
    private static func lower(_ kind: MinuteRain.Kind, _ level: Int) -> String {
        (kind == .rain ? ["dry", "mist", "drizzle", "rain", "heavy rain"]
                       : ["dry", "flurries", "light snow", "snow", "heavy snow"])[level]
    }

    static func level(_ mmPerHour: Double) -> Int {
        switch mmPerHour {
        case ..<MinuteRain.dryBelow: 0
        case ..<0.5: 1
        case ..<2.5: 2
        case ..<7.6: 3
        default: 4
        }
    }

    /// The first minute from `i` that starts a real dry spell: at least `dryStretch` minutes, or
    /// dry to the end of the hour (when that's at least a few minutes away).
    static func dryStart(_ rain: MinuteRain, from i: Int) -> Int? {
        guard i < rain.count else { return nil }
        return (max(0, i)..<rain.count).first { j in
            let run = j..<min(rain.count, j + dryStretch)
            let toEnd = run.upperBound == rain.count
            return run.allSatisfy { !rain.isWet($0) } && (run.count >= dryStretch || (toEnd && run.count >= 3))
        }
    }

    static func at(_ rain: MinuteRain, _ i0: Int) -> RainStatus {
        guard rain.count > 0 else { return RainStatus(headline: "Dry", detail: "", level: 0, rate: 0, dryAt: 0) }
        let i = min(max(0, i0), rain.count - 1)
        let clock = RainClock.string
        let r = rain.rates[i]
        let lvl = level(r)
        let words = scale(rain.kind)

        if lvl == 0 {
            guard let next = ((i + 1)..<rain.count).first(where: { rain.isWet($0) }) else {
                return RainStatus(headline: "Dry \(rain.toTheEnd)", detail: "", level: 0, rate: 0, dryAt: i)
            }
            let after = dryStart(rain, from: next)
            let peak = rain.rates[next..<(after ?? rain.count)].max() ?? 0
            let what = lower(rain.kind, level(peak))
            let detail = after.map { "Then \(what) until \(rain.time($0))." }
                ?? "Then \(what) \(rain.toTheEnd)."
            return RainStatus(headline: "Dry until \(rain.time(next))", detail: detail,
                              level: 0, rate: 0, dryAt: i)
        }

        let dry = dryStart(rain, from: i)
        // A change only counts when it holds for a few minutes; a one-minute dip isn't news.
        var eases = ((i + 1)..<rain.count).first { j in
            (j..<min(rain.count, j + 3)).allSatisfy { level(rain.rates[$0]) < lvl }
        }
        // Easing into a minute or two of mist before it stops is just "until it stops".
        if let e = eases, let d = dry, d - e <= 3 { eases = d }
        let headline: String
        var detail: String
        if let eases {
            headline = "\(words[lvl]) until \(rain.time(eases))"
            if let dry, dry == eases {
                detail = "Then dry."
            } else if let dry {
                detail = "Then \(lower(rain.kind, level(rain.rates[eases]))), dry by \(rain.time(dry))."
            } else {
                detail = "Then \(lower(rain.kind, level(rain.rates[eases]))). No dry spell \(rain.span)."
            }
        } else {
            headline = i < 5 && rain.count <= 60 ? "\(words[lvl]) all hour" : "\(words[lvl]) through \(clock(rain.end))"
            detail = "No dry spell \(rain.span)."
        }
        if dry == nil {
            // Without a break, say when it's lightest, so there's still something to plan by.
            let lightest = ((i + 1)..<rain.count).min { rain.rates[$0] < rain.rates[$1] }
            if let l = lightest, rain.rates[l] < r * 0.6 {
                detail = "No dry spell \(rain.span). Lightest around \(clock(rain.date(at: l)))."
            }
        }
        return RainStatus(headline: headline, detail: detail, level: lvl, rate: r, dryAt: dry)
    }
}

enum RainClock {
    /// "9:52": no am or pm, the way people read a clock about the next hour.
    static func string(_ d: Date) -> String { formatter.string(from: d) }
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm"
        return f
    }()
}

/// The moment worth being told about: when heavy rain eases to drizzle or lighter, or when it
/// stops. While it's pouring that's the easing; once it's light, it's the stop.
struct RainTurn: Hashable {
    let at: Int
    let stops: Bool
}

extension RainStatus {
    static func turn(_ rain: MinuteRain, from n: Int) -> RainTurn? {
        guard rain.count > 0 else { return nil }
        let i = min(max(0, n), rain.count - 1)
        let lvl = level(rain.rates[i])
        guard lvl > 0 else { return nil }
        let dry = dryStart(rain, from: i)
        if lvl >= 3, let e = ((i + 1)..<rain.count).first(where: { j in
            (j..<min(rain.count, j + 3)).allSatisfy { level(rain.rates[$0]) <= 2 }
        }) {
            // Easing into a few minutes of drizzle right before it stops is just "it stops".
            if let d = dry, d - e <= 3 { return RainTurn(at: d, stops: true) }
            return RainTurn(at: e, stops: false)
        }
        return dry.map { RainTurn(at: $0, stops: true) }
    }
}
