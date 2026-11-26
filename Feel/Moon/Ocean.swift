import Foundation

/// The sea near a place, all from free United States public data:
///   tides        NOAA tide predictions (a year of highs and lows, so king tides can be told apart)
///   surge        NOAA's live water gauges against the tide table: how far a storm is pushing the water up
///   swell now    NOAA's buoys
///   swell ahead  the National Weather Service's marine forecast, about a week out
///   warnings     the Weather Service's coastal alerts (high surf, coastal flood, hurricane...)
///   storms       the National Hurricane Center's list of active tropical storms
/// The tide, gauge, buoy and hurricane requests don't carry where you are: the app downloads the
/// whole list and picks the nearest itself. The two Weather Service requests carry the place's
/// coordinates, as the "Why" notes already do.
struct Tides {
    struct Turn: Hashable {
        let at: Date
        let feet: Double
        let isHigh: Bool
    }

    let station: String
    let kilometresAway: Double
    let turns: [Turn]                    // highs and lows in order, about a year of them
    /// A high tide at or above this is among the year's very highest (the top 20 or so of ~700).
    let kingFeet: Double
    let lowest: Double, highest: Double

    init(station: String, kilometresAway: Double, turns: [Turn]) {
        self.station = station
        self.kilometresAway = kilometresAway
        self.turns = turns
        let highs = turns.filter(\.isHigh).map(\.feet).sorted(by: >)
        kingFeet = highs.isEmpty ? .infinity : highs[min(19, highs.count - 1)]
        lowest = turns.map(\.feet).min() ?? 0
        highest = turns.map(\.feet).max() ?? 1
    }

    /// Water height at a moment, in feet above the average lowest tide: a smooth swing between the
    /// turn before and the turn after.
    func height(at date: Date) -> Double? {
        guard let i = index(after: date), i > 0 else { return nil }
        let a = turns[i - 1], b = turns[i]
        let t = date.timeIntervalSince(a.at) / b.at.timeIntervalSince(a.at)
        return a.feet + (b.feet - a.feet) * (1 - cos(.pi * t)) / 2
    }

    /// The first turn after a moment (binary search: the dial asks many times a second).
    private func index(after date: Date) -> Int? {
        var lo = 0, hi = turns.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if turns[mid].at > date { hi = mid } else { lo = mid + 1 }
        }
        return lo < turns.count ? lo : nil
    }

    func next(after date: Date) -> Turn? { index(after: date).map { turns[$0] } }

    func highs(in span: DateInterval) -> [Turn] {
        guard let i = index(after: span.start) else { return [] }
        return turns[i...].prefix { $0.at < span.end }.filter(\.isHigh)
    }
}

/// How far the water is standing above (or below) the tide table right now. Storms, low pressure
/// and onshore wind push it up; that's the "surge" that turns a king tide into a flood.
struct Surge {
    let station: String
    let feet: Double
    let at: Date
}

/// Waves at one moment: measured by a buoy, or forecast.
struct Swell {
    let metres: Double                   // significant wave height
    let seconds: Double                  // dominant period: the gap between the big waves
    let fromDegrees: Double?

    var feet: Double { metres * 3.28084 }

    /// Wave power grows with height squared times period, so a long, slow swell counts for far
    /// more than a short chop of the same height. 0 still ... 4 thundering.
    var level: Int {
        switch metres * metres * seconds {
        case ..<3: return 0
        case ..<12: return 1
        case ..<40: return 2
        case ..<120: return 3
        default: return 4
        }
    }

    static let words = ["Still", "Lapping", "Rolling", "Dancing", "Thundering"]
    var word: String { Swell.words[level] }

    var from: String? {
        guard let d = fromDegrees else { return nil }
        let names = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]
        return names[Int(((d + 22.5).truncatingRemainder(dividingBy: 360)) / 45)]
    }
}

struct Buoy {
    let id: String
    let latitude: Double, longitude: Double
    let kilometresAway: Double
    let at: Date
    let swell: Swell
}

/// The Weather Service's forecast of the waves offshore, in steps of a few hours for about a week.
struct SwellForecast {
    struct Span { let start: Date; let end: Date; let value: Double }
    let height: [Span], period: [Span], direction: [Span]

    var end: Date { height.last?.end ?? .distantPast }

    private static func value(_ spans: [Span], at d: Date) -> Double? {
        spans.first { $0.start <= d && d < $0.end }?.value
    }

    func swell(at date: Date) -> Swell? {
        guard let h = Self.value(height, at: date), let p = Self.value(period, at: date) else { return nil }
        return Swell(metres: h, seconds: p, fromDegrees: Self.value(direction, at: date))
    }

    /// The biggest swell in a span, and when.
    func peak(in span: DateInterval) -> (at: Date, swell: Swell)? {
        var best: (Date, Swell)?
        var t = span.start
        while t < span.end {
            if let s = swell(at: t), s.metres * s.metres * s.seconds > (best.map { $0.1.metres * $0.1.metres * $0.1.seconds } ?? -1) {
                best = (t, s)
            }
            t = t.addingTimeInterval(3600)
        }
        return best.map { (at: $0.0, swell: $0.1) }
    }
}

/// A coastal warning in force or coming: high surf, coastal flood, hurricane, storm surge...
struct SeaAlert: Identifiable {
    let id: String
    let event: String                    // "High Surf Warning"
    let onset: Date, ends: Date
    let what: String                     // the forecasters' one line on what to expect
    let severe: Bool
}

/// A named tropical storm somewhere in reach of this coast.
struct TropicalStorm: Identifiable {
    let id: String
    let title: String                    // "Hurricane Lee"
    let kilometresAway: Double
    let bearing: String                  // "southeast"
    let windMph: Int
}

/// Everything known about the sea at a place. Any part can be missing.
struct Sea {
    var tides: Tides?
    var surge: Surge?
    var buoy: Buoy?
    var forecast: SwellForecast?
    var alerts: [SeaAlert] = []
    var storms: [TropicalStorm] = []
}

enum Ocean {
    /// Further than this from a tide station, the place isn't by the sea in any useful sense.
    static let reachKm = 80.0

    private static func km(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = Double.pi / 180
        let a = sin((lat2 - lat1) * r / 2), b = sin((lon2 - lon1) * r / 2)
        return 2 * 6371 * asin(min(1, sqrt(a * a + cos(lat1 * r) * cos(lat2 * r) * b * b)))
    }

    private static func compass(fromLat lat1: Double, _ lon1: Double, to lat2: Double, _ lon2: Double) -> String {
        let r = Double.pi / 180
        let y = sin((lon2 - lon1) * r) * cos(lat2 * r)
        let x = cos(lat1 * r) * sin(lat2 * r) - sin(lat1 * r) * cos(lat2 * r) * cos((lon2 - lon1) * r)
        let deg = (atan2(y, x) / r + 360).truncatingRemainder(dividingBy: 360)
        return ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"][Int(((deg + 22.5).truncatingRemainder(dividingBy: 360)) / 45)]
    }

    private static func fetch(_ url: String) async throws -> Data {
        var req = URLRequest(url: URL(string: url)!)
        req.timeoutInterval = 25
        req.setValue("Kairos weather app (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    private static let gmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "GMT")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// Everything, gathered side by side. Each part fails on its own without taking the rest down.
    ///
    /// The sea shown is the open coast, not the nearest tidal water: from Manhattan that's an ocean
    /// beach on Long Island, not the East River. The wave buoy shows where the open sea is, so of the
    /// tide stations within reach, the one nearest that buoy (with a little weight on being near
    /// you) is taken as the beach, and the tide, gauge and warnings are all read there.
    static func sea(latitude: Double, longitude: Double) async -> Sea {
        async let buoy = try? buoy(latitude: latitude, longitude: longitude)
        async let storms = try? storms(latitude: latitude, longitude: longitude)
        let b = await buoy ?? nil
        let beach = try? await beach(latitude: latitude, longitude: longitude, buoy: b)
        let at = beach.map { ($0.0.lat, $0.0.lng) } ?? (latitude, longitude)
        async let tides: Tides? = beach == nil ? nil : try? tides(at: beach!.0, kilometresAway: beach!.1)
        async let surge = try? surge(latitude: at.0, longitude: at.1)
        async let alerts = try? alerts(latitude: at.0, longitude: at.1)
        var sea = Sea(tides: await tides, surge: await surge ?? nil, buoy: b,
                      alerts: await alerts ?? [], storms: await storms ?? [])
        // The wave forecast is asked for out at sea (at the buoy), where the forecasters make one.
        if sea.tides != nil, let b = sea.buoy {
            sea.forecast = try? await swellForecast(latitude: b.latitude, longitude: b.longitude)
        }
        return sea
    }

    // MARK: Tides

    private struct StationList: Decodable {
        struct Station: Decodable { let id: String; let name: String; let lat: Double; let lng: Double }
        let stations: [Station]
    }

    /// One of NOAA's station lists, kept for a month.
    private static func stations(_ type: String) async throws -> [StationList.Station] {
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("noaa-\(type)-stations.json")
        if let made = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           made > Date().addingTimeInterval(-30 * 86_400), let data = try? Data(contentsOf: file),
           let list = try? JSONDecoder().decode(StationList.self, from: data) {
            return list.stations
        }
        let data = try await fetch("https://api.tidesandcurrents.noaa.gov/mdapi/prod/webapi/stations.json?type=\(type)")
        let list = try JSONDecoder().decode(StationList.self, from: data)
        try? data.write(to: file)
        return list.stations
    }

    private static func nearest(_ type: String, latitude: Double, longitude: Double) async throws -> (StationList.Station, Double)? {
        let all = try await stations(type)
        guard let near = all.min(by: { km(latitude, longitude, $0.lat, $0.lng) < km(latitude, longitude, $1.lat, $1.lng) })
        else { return nil }
        let away = km(latitude, longitude, near.lat, near.lng)
        return away <= reachKm ? (near, away) : nil
    }

    private static func datagetter(_ query: String) -> String {
        "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter?application=Kairos&datum=MLLW&time_zone=gmt&units=english&format=json&" + query
    }

    /// The tide station that stands for "the sea" here. With a wave buoy, the station within reach
    /// that is nearest the buoy, counting half the distance from you as well, so a beach facing the
    /// open sea wins over a river or a back bay. Without one, simply the nearest station. Nil when
    /// the place is too far from the sea (or outside the United States).
    private static func beach(latitude: Double, longitude: Double, buoy: Buoy?) async throws -> (StationList.Station, Double)? {
        guard let b = buoy else { return try await nearest("tidepredictions", latitude: latitude, longitude: longitude) }
        let all = try await stations("tidepredictions")
        let score = { (s: StationList.Station) in km(s.lat, s.lng, b.latitude, b.longitude) + 0.5 * km(latitude, longitude, s.lat, s.lng) }
        guard let best = all.filter({ km(latitude, longitude, $0.lat, $0.lng) <= reachKm }).min(by: { score($0) < score($1) })
        else { return nil }
        return (best, km(latitude, longitude, best.lat, best.lng))
    }

    /// Highs and lows at the nearest station, half a year either side of today. Nil when the
    /// place is too far from the sea (or outside the United States).
    static func tides(latitude: Double, longitude: Double) async throws -> Tides? {
        guard let (near, away) = try await nearest("tidepredictions", latitude: latitude, longitude: longitude) else { return nil }
        return try await tides(at: near, kilometresAway: away)
    }

    private static func tides(at near: StationList.Station, kilometresAway away: Double) async throws -> Tides? {
        struct Predictions: Decodable {
            struct P: Decodable { let t: String; let v: String; let type: String }
            let predictions: [P]
        }
        let day = gmt.copy() as! DateFormatter
        day.dateFormat = "yyyyMMdd"
        let begin = day.string(from: Date().addingTimeInterval(-183 * 86_400))
        let end = day.string(from: Date().addingTimeInterval(183 * 86_400))
        let data = try await fetch(datagetter("product=predictions&interval=hilo&begin_date=\(begin)&end_date=\(end)&station=\(near.id)"))
        day.dateFormat = "yyyy-MM-dd HH:mm"
        let turns = try JSONDecoder().decode(Predictions.self, from: data).predictions.compactMap { p -> Tides.Turn? in
            guard let at = day.date(from: p.t), let v = Double(p.v) else { return nil }
            return Tides.Turn(at: at, feet: v, isHigh: p.type == "H")
        }
        return turns.isEmpty ? nil : Tides(station: near.name, kilometresAway: away, turns: turns)
    }

    /// The latest gauge reading at the nearest station that has a gauge, against its prediction
    /// for the same minute.
    static func surge(latitude: Double, longitude: Double) async throws -> Surge? {
        guard let (near, _) = try await nearest("waterlevels", latitude: latitude, longitude: longitude) else { return nil }
        struct Seen: Decodable { struct D: Decodable { let t: String; let v: String }; let data: [D] }
        struct Told: Decodable { struct P: Decodable { let t: String; let v: String }; let predictions: [P] }
        async let seenData = fetch(datagetter("product=water_level&date=latest&station=\(near.id)"))
        async let toldData = fetch(datagetter("product=predictions&date=latest&station=\(near.id)"))
        let seen = try JSONDecoder().decode(Seen.self, from: await seenData).data
        let told = try JSONDecoder().decode(Told.self, from: await toldData).predictions
        guard let s = seen.last, let level = Double(s.v),
              let p = told.last(where: { $0.t == s.t }) ?? told.last, let expected = Double(p.v) else { return nil }
        let clock = gmt.copy() as! DateFormatter
        clock.dateFormat = "yyyy-MM-dd HH:mm"
        guard let at = clock.date(from: s.t), at > Date().addingTimeInterval(-2 * 3600) else { return nil }
        return Surge(station: near.name, feet: level - expected, at: at)
    }

    // MARK: Swell

    /// The latest reading from the nearest buoy that measures waves, within about 150 km.
    static func buoy(latitude: Double, longitude: Double) async throws -> Buoy? {
        let data = try await fetch("https://www.ndbc.noaa.gov/data/latest_obs/latest_obs.txt")
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var best: Buoy?
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "GMT")!
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true)
            // STN LAT LON YYYY MM DD hh mm WDIR WSPD GST WVHT DPD APD MWD ...
            guard f.count > 14, let lat = Double(f[1]), let lon = Double(f[2]),
                  let h = Double(f[11]), let p = Double(f[12]), p > 0 else { continue }
            let away = km(latitude, longitude, lat, lon)
            guard away <= 150, away < (best?.kilometresAway ?? .infinity) else { continue }
            let parts = f[3...7].compactMap { Int($0) }
            guard parts.count == 5, let at = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2],
                                                                           hour: parts[3], minute: parts[4])),
                  at > Date().addingTimeInterval(-3 * 3600) else { continue }
            best = Buoy(id: String(f[0]), latitude: lat, longitude: lon, kilometresAway: away, at: at,
                        swell: Swell(metres: h, seconds: p, fromDegrees: Double(f[14])))
        }
        return best
    }

    /// The Weather Service's wave forecast for a spot at sea.
    static func swellForecast(latitude: Double, longitude: Double) async throws -> SwellForecast? {
        struct Point: Decodable { struct P: Decodable { let forecastGridData: String }; let properties: P }
        struct Grid: Decodable {
            struct Series: Decodable { struct V: Decodable { let validTime: String; let value: Double? }; let values: [V] }
            struct P: Decodable {
                let waveHeight: Series?, wavePeriod: Series?, primarySwellDirection: Series?
            }
            let properties: P
        }
        let where_ = String(format: "%.3f,%.3f", latitude, longitude)
        let point = try JSONDecoder().decode(Point.self, from: await fetch("https://api.weather.gov/points/\(where_)"))
        let grid = try JSONDecoder().decode(Grid.self, from: await fetch(point.properties.forecastGridData)).properties
        let iso = ISO8601DateFormatter()
        func spans(_ s: Grid.Series?) -> [SwellForecast.Span] {
            (s?.values ?? []).compactMap { v in
                let parts = v.validTime.split(separator: "/")
                guard parts.count == 2, let value = v.value, let start = iso.date(from: String(parts[0])),
                      let length = duration(String(parts[1])) else { return nil }
                return .init(start: start, end: start.addingTimeInterval(length), value: value)
            }
        }
        let f = SwellForecast(height: spans(grid.waveHeight), period: spans(grid.wavePeriod),
                              direction: spans(grid.primarySwellDirection))
        return f.height.isEmpty || f.period.isEmpty ? nil : f
    }

    /// "PT6H", "P1D", "P1DT12H" in seconds.
    private static func duration(_ s: String) -> TimeInterval? {
        var total = 0.0, number = "", inTime = false
        for c in s.dropFirst() {
            if c == "T" { inTime = true }
            else if c.isNumber { number.append(c) }
            else {
                guard let n = Double(number) else { return nil }
                number = ""
                switch (c, inTime) {
                case ("D", false): total += n * 86_400
                case ("H", true): total += n * 3600
                case ("M", true): total += n * 60
                default: return nil
                }
            }
        }
        return total > 0 ? total : nil
    }

    // MARK: Warnings and storms

    /// Coastal warnings for the place: the ones about the sea, soonest first.
    static func alerts(latitude: Double, longitude: Double) async throws -> [SeaAlert] {
        struct Reply: Decodable {
            struct F: Decodable {
                struct P: Decodable {
                    let id: String, event: String, severity: String?, description: String?
                    let onset: String?, effective: String?, ends: String?, expires: String?
                }
                let properties: P
            }
            let features: [F]
        }
        let where_ = String(format: "%.3f,%.3f", latitude, longitude)
        let reply = try JSONDecoder().decode(Reply.self, from: await fetch("https://api.weather.gov/alerts/active?point=\(where_)"))
        let about = ["surf", "coastal flood", "hurricane", "tropical storm", "storm surge", "rip current",
                     "beach hazard", "tsunami", "typhoon", "lakeshore flood"]
        let iso = ISO8601DateFormatter()
        return reply.features.map(\.properties).compactMap { p -> SeaAlert? in
            let name = p.event.lowercased()
            guard about.contains(where: name.contains),
                  let onset = (p.onset ?? p.effective).flatMap(iso.date), let ends = (p.ends ?? p.expires).flatMap(iso.date)
            else { return nil }
            return SeaAlert(id: p.id, event: p.event, onset: onset, ends: ends,
                            what: what(p.description ?? "", for: p.event),
                            severe: ["Severe", "Extreme"].contains(p.severity ?? ""))
        }
        .sorted { $0.onset < $1.onset }
    }

    /// The forecasters' "* WHAT..." line. When one bulletin covers two warnings ("For the High
    /// Surf Warning, ..."), just the sentence for this one.
    private static func what(_ description: String, for event: String) -> String {
        let flat = description.replacingOccurrences(of: "\n", with: " ")
        guard let start = flat.range(of: "WHAT...") else { return "" }
        var text = String(flat[start.upperBound...])
        if let stop = text.range(of: "* W") { text = String(text[..<stop.lowerBound]) }
        if let own = text.range(of: "For the \(event), ", options: .caseInsensitive) {
            text = String(text[own.upperBound...])
            if let next = text.range(of: ". For the ") { text = String(text[..<next.lowerBound]) }
        }
        text = text.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return text.isEmpty ? "" : text.prefix(1).uppercased() + text.dropFirst() + "."
    }

    /// Named tropical storms within about 2,500 km: close enough to send swell here.
    static func storms(latitude: Double, longitude: Double) async throws -> [TropicalStorm] {
        struct Reply: Decodable {
            struct S: Decodable {
                let id: String, name: String, classification: String
                let intensity: String?, latitudeNumeric: Double?, longitudeNumeric: Double?
            }
            let activeStorms: [S]
        }
        let reply = try JSONDecoder().decode(Reply.self, from: await fetch("https://www.nhc.noaa.gov/CurrentStorms.json"))
        let kinds = ["HU": "Hurricane", "MH": "Major Hurricane", "TS": "Tropical Storm", "TD": "Tropical Depression",
                     "STS": "Subtropical Storm", "PTC": "Post-Tropical Cyclone", "TY": "Typhoon"]
        return reply.activeStorms.compactMap { s -> TropicalStorm? in
            guard let lat = s.latitudeNumeric, let lon = s.longitudeNumeric else { return nil }
            let away = km(latitude, longitude, lat, lon)
            guard away <= 2500 else { return nil }
            let knots = Double(s.intensity ?? "") ?? 0
            return TropicalStorm(id: s.id, title: "\(kinds[s.classification] ?? "Storm") \(s.name)", kilometresAway: away,
                                 bearing: compass(fromLat: latitude, longitude, to: lat, lon), windMph: Int((knots * 1.15078 / 5).rounded()) * 5)
        }
        .sorted { $0.kilometresAway < $1.kilometresAway }
    }
}
