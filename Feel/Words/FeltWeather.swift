import Foundation

// MARK: - Output

enum FeltKind: String, Codable, CaseIterable {
    case warmth, moisture, wind, sky, wet, sun
}

enum PrecipKind: String, Codable, Hashable {
    case none, drizzle, rain, snow, sleet, storm
}

struct FeltDimension: Codable, Hashable {
    let kind: FeltKind
    let word: String
    /// 0 = unremarkable … 1 = dominates how it feels right now.
    let salience: Double
    /// Nouns join with "with" ("Hot with harsh sun"); adjectives with "and".
    let isNoun: Bool
}

struct FeltFact: Codable, Hashable {
    let kind: FeltKind
    /// Full version for the details card: "Wind 11 mph from the W, gusts 26"
    let text: String
    /// Glanceable version for the evidence line: "Gusts 26 mph"
    let short: String
    /// Everyday-language version for the front of the details card: "Gusty. It'll grab at your coat."
    var plain: String = ""
    /// SF Symbol for the row (a moon at night, fog when foggy).
    var symbol: String = ""
}

/// How the weather feels, in words, with the facts behind them.
struct FeltWeather: Codable, Hashable {
    /// "Raw", "Bright and chilly", "Hot with harsh sun"
    let headline: String
    /// "easing by 3 pm", "rain from 5 pm", nil when nothing changes soon
    let trend: String?
    /// Which compound word fired, if any
    let compound: String?
    /// Plain meaning of the compound word: "cold, damp and windy"
    let meaning: String?
    /// Every dimension, most salient first
    let dimensions: [FeltDimension]
    /// The 2–3 facts that justify the headline
    let evidence: [FeltFact]
    /// Every fact, in a fixed order
    let facts: [FeltFact]
}

// MARK: - Measurements

/// One hour converted into the units people feel weather in.
struct FeltInputs {
    let date: Date
    let reading: FeelReading
    let feelF: Double
    let airF: Double
    let dewF: Double
    let humidity: Double
    let windMph: Double
    let gustMph: Double
    let windFrom: Double?
    let cloud: Double
    let precipInHr: Double
    let precipChance: Double
    let precip: PrecipKind
    let sky: Sky
    let sunElevation: Double
    let irradiance: Double
    let uv: Int

    var isDay: Bool { sunElevation > -0.83 }

    init(_ h: HourSample, latitude: Double, longitude: Double) {
        let r = FeelCalculator.reading(for: h, latitude: latitude, longitude: longitude)
        reading = r
        date = h.date
        feelF = r.feelC.fahrenheit
        airF = h.airC.fahrenheit
        dewF = Self.dewPointC(airC: h.airC, humidity: h.humidity).fahrenheit
        humidity = h.humidity
        windMph = h.windMS * 2.23694
        gustMph = max(h.gustMS, h.windMS) * 2.23694
        windFrom = h.windFromDegrees
        cloud = h.cloudCover
        precipInHr = h.precipMMPerHour / 25.4
        precipChance = h.precipChance
        sky = h.sky
        sunElevation = SolarPosition.elevation(at: h.date, latitude: latitude, longitude: longitude)
        irradiance = SolarPosition.irradiance(elevationDegrees: sunElevation, cloudCover: h.cloudCover)
        uv = h.uvIndex
        precip = h.precipKind ?? Self.inferPrecip(h)
    }

    /// Magnus formula.
    static func dewPointC(airC t: Double, humidity: Double) -> Double {
        let rh = max(0.01, min(1, humidity))
        let a = 17.27, b = 237.7
        let g = (a * t) / (b + t) + log(rh)
        return b * g / (a - g)
    }

    static func inferPrecip(_ h: HourSample) -> PrecipKind {
        if h.sky == .storm { return .storm }
        let falling = h.precipMMPerHour > 0.05
        guard falling || h.sky.isWet || h.sky == .snow else { return .none }
        if h.sky == .snow || h.airC <= 0 { return .snow }
        return h.precipMMPerHour < 0.5 ? .drizzle : .rain
    }

    func levels() -> FeltLevels {
        let wet = FeltLexicon.wetLevel(precip, inchesPerHour: precipInHr)
        return FeltLevels(
            warmth: FeltLexicon.warmthIndex(feelF),
            wind: FeltLexicon.windLevel(windMph),
            wet: wet,
            sky: FeltLexicon.skyClass(sky: sky, cloud: cloud, wet: wet > 0),
            gusty: FeltLexicon.isGusty(windMph: windMph, gustMph: gustMph),
            damp: FeltLexicon.isDamp(airF: airF, humidity: humidity),
            isDay: isDay
        )
    }
}

// MARK: - Engine

enum FeltEngine {

    /// Describe hour `i` of a forecast. Looks up to 6 hours ahead for the trend.
    static func describe(hours: [HourSample], at i: Int, latitude: Double, longitude: Double,
                         timeZone: TimeZone = .current, units: FeltUnits = .imperial) -> FeltWeather {
        let x = FeltInputs(hours[i], latitude: latitude, longitude: longitude)
        let l = x.levels()
        let dims = dimensions(x, l)

        let (headline, covered, compound) = compose(x, l, dims)
        let ahead = hours[(i + 1)..<min(hours.count, i + 7)]
            .map { FeltInputs($0, latitude: latitude, longitude: longitude) }
        let trend = trendPhrase(now: x, nowLevels: l, ahead: ahead, timeZone: timeZone)

        let all = facts(x, l, dims, units: units)
        // Evidence = the facts behind the words, strongest first. A dimension that isn't
        // actually remarkable right now (salience 0) can't be evidence, even if a compound covers it.
        func salience(_ k: FeltKind) -> Double { dims.first { $0.kind == k }?.salience ?? 0 }
        var kinds = covered.filter { salience($0) > 0 }.sorted { salience($0) > salience($1) }
        if !kinds.contains(.warmth) { kinds.append(.warmth) }
        // The corner already shows the temperature, so its slot in the evidence shows humidity.
        // (The thermometer reading lives in the tap-to-open facts.)
        kinds = kinds.map { $0 == .warmth ? .moisture : $0 }
        kinds = kinds.enumerated().filter { i, k in kinds.firstIndex(of: k) == i }.map(\.element)
        let evidence = kinds.compactMap { k in all.first { $0.kind == k } }

        let meaning = compound.flatMap { c in FeltLexicon.compounds.first { $0.word == c }?.meaning }
        return FeltWeather(headline: headline, trend: trend, compound: compound, meaning: meaning,
                           dimensions: dims, evidence: Array(evidence.prefix(3)), facts: all)
    }

    // MARK: Dimensions

    static func dimensions(_ x: FeltInputs, _ l: FeltLevels) -> [FeltDimension] {
        let words: [(FeltKind, FeltLexicon.Word)] = [
            (.warmth, FeltLexicon.warmth(x.feelF)),
            (.moisture, FeltLexicon.moisture(dewF: x.dewF, airF: x.airF, humidity: x.humidity, wet: l.wet > 0)),
            (.wind, FeltLexicon.wind(windMph: x.windMph, gustMph: x.gustMph, feelF: x.feelF)),
            (.sky, FeltLexicon.sky(skyClass: l.sky, isDay: x.isDay, wet: l.wet > 0)),
            (.wet, FeltLexicon.wet(x.precip, inchesPerHour: x.precipInHr)),
            (.sun, FeltLexicon.sun(irradiance: x.irradiance, feelF: x.feelF, isDay: x.isDay)),
        ]
        return words
            .map { FeltDimension(kind: $0.0, word: $0.1.word, salience: $0.1.salience, isNoun: $0.1.isNoun) }
            .sorted { $0.salience > $1.salience }
    }

    // MARK: Headline

    /// Returns the headline, the dimensions it speaks for (in reading order), and the compound used.
    static func compose(_ x: FeltInputs, _ l: FeltLevels, _ dims: [FeltDimension])
        -> (String, [FeltKind], String?) {

        if let c = FeltLexicon.compounds.first(where: { $0.test(x, l) }) {
            // A compound can carry one more strong, uncovered dimension: "Raw and pouring".
            let extra = dims.first { !c.covers.contains($0.kind) && $0.salience >= 0.6 }
            var text = c.word.capitalizedFirst
            if let e = extra { text += (e.isNoun ? " with " : " and ") + e.word }
            let covered = FeltLexicon.order.filter { c.covers.contains($0) } + (extra.map { [$0.kind] } ?? [])
            return (text, covered, c.word)
        }

        let strong = dims.filter { $0.salience >= 0.3 }
        guard let first = strong.first else {
            // Nothing stands out: just say how warm it is.
            let w = dims.first { $0.kind == .warmth }!
            return (w.word.capitalizedFirst, [.warmth], nil)
        }

        var picked = [first]
        if let warmth = dims.first(where: { $0.kind == .warmth }), first.kind != .warmth, warmth.salience >= 0.35 {
            picked.append(warmth)
        } else if let second = strong.dropFirst().first {
            picked.append(second)
        }

        // Reading order, nouns last.
        picked.sort { a, b in
            if a.isNoun != b.isNoun { return !a.isNoun }
            return FeltLexicon.order.firstIndex(of: a.kind)! < FeltLexicon.order.firstIndex(of: b.kind)!
        }
        var text = picked[0].word.capitalizedFirst
        if picked.count > 1 { text += (picked[1].isNoun ? " with " : " and ") + picked[1].word }
        return (text, picked.map(\.kind), nil)
    }

    // MARK: Trend

    static func trendPhrase(now x: FeltInputs, nowLevels l: FeltLevels, ahead: [FeltInputs],
                            timeZone: TimeZone) -> String? {
        let fmt = DateFormatter()
        fmt.timeZone = timeZone
        fmt.dateFormat = "h a"
        func at(_ d: Date) -> String { fmt.string(from: d).lowercased() }

        var wet: String?, warmth: String?, wind: String?, sky: String?
        for a in ahead {
            let n = a.levels()
            if wet == nil {
                if l.wet == 0, n.wet > 0 { wet = "\(FeltLexicon.wetNoun(a.precip)) from \(at(a.date))" }
                else if l.wet > 0, n.wet == 0 { wet = "drying out by \(at(a.date))" }
            }
            if warmth == nil, abs(n.warmth - l.warmth) >= 2 {
                warmth = "turning \(FeltLexicon.warmthBands[n.warmth].word) by \(at(a.date))"
            }
            if wind == nil {
                if l.wind >= 3, n.wind <= l.wind - 2 { wind = "wind easing by \(at(a.date))" }
                else if n.wind >= 3, n.wind >= l.wind + 2 {
                    wind = "turning \(FeltLexicon.windLevels[n.wind].word.word) by \(at(a.date))"
                }
            }
            if sky == nil, n.isDay, n.wet == 0, l.wet == 0 {
                if l.sky == 3, n.sky < 3 { sky = "fog lifting by \(at(a.date))" }
                else if l.sky == 2, n.sky == 0 { sky = "clearing by \(at(a.date))" }
                else if l.sky == 0, n.sky >= 2, l.isDay { sky = "clouding over by \(at(a.date))" }
            }
        }
        return wet ?? warmth ?? wind ?? sky
    }

    // MARK: Facts

    static func facts(_ x: FeltInputs, _ l: FeltLevels, _ dims: [FeltDimension],
                      units u: FeltUnits = .imperial) -> [FeltFact] {
        var out: [FeltFact] = []
        func n(_ v: Double) -> Int { Int(v.rounded()) }

        out.append(FeltFact(kind: .warmth,
                            text: "Feels \(u.temp(x.feelF)), thermometer \(u.temp(x.airF))",
                            // The corner already shows how it feels; the evidence gives the real reading.
                            short: "Thermometer \(u.temp(x.airF))"))

        if x.windMph < 4 {
            out.append(FeltFact(kind: .wind, text: "Wind calm", short: "Calm"))
        } else {
            let gusting = x.gustMph - x.windMph >= 8
            var t = "Wind \(u.speed(x.windMph))"
            if let d = x.windFrom { t += " from the \(compass(d))" }
            if gusting { t += ", gusts \(u.speedNumber(x.gustMph))" }
            out.append(FeltFact(kind: .wind, text: t,
                                short: gusting ? "Gusts \(u.speed(x.gustMph))" : "Wind \(u.speed(x.windMph))"))
        }

        out.append(FeltFact(kind: .moisture,
                            text: "Dew point \(u.temp(x.dewF)), \(n(x.humidity * 100))% humidity",
                            short: "Humidity \(n(x.humidity * 100))%"))

        let (skyText, skyShort): (String, String) = switch l.sky {
        case 3: ("Fog", "Fog")
        case 0: x.isDay ? ("Clear sky", "Clear sky") : ("Clear night", "Clear night")
        case 1: ("\(n(x.cloud * 100))% cloud cover", "Some cloud")
        default: ("\(n(x.cloud * 100))% cloud cover", "Overcast")
        }
        out.append(FeltFact(kind: .sky, text: skyText, short: skyShort))

        if l.wet > 0 {
            let noun = FeltLexicon.wetNoun(x.precip)
            let strength = x.precip == .storm || x.precip == .sleet ? ""
                : (l.wet == 1 ? "Light " : l.wet == 3 ? "Heavy " : "Steady ")
            let short = (strength + noun).capitalizedFirst
            out.append(FeltFact(kind: .wet, text: x.precipInHr >= 0.005
                ? "\(noun.capitalizedFirst), \(u.rain(x.precipInHr))" : noun.capitalizedFirst,
                short: short))
        } else if x.precipChance >= 0.2 {
            let pct = "\(n(x.precipChance * 100))% chance of rain"
            out.append(FeltFact(kind: .wet, text: pct, short: pct))
        } else {
            out.append(FeltFact(kind: .wet, text: "Dry", short: "Dry"))
        }

        out.append(FeltFact(kind: .sun,
                            text: x.isDay ? "UV \(x.uv), sun \(n(x.sunElevation))° high" : "Sun down",
                            short: x.isDay ? "UV \(x.uv)" : "Sun down"))

        for i in out.indices {
            out[i].plain = FeltPlainTalk.line(out[i].kind, x, l)
            out[i].symbol = FeltPlainTalk.symbol(out[i].kind, x, l)
        }
        return out
    }

    static func compass(_ deg: Double) -> String {
        let p = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        return p[Int((deg.truncatingRemainder(dividingBy: 360) / 22.5).rounded()) % 16]
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// How facts are written. The engine always reasons in °F and mph; only the display changes.
enum FeltUnits: String, CaseIterable {
    case imperial, metric

    /// What most people where this device lives would expect.
    static var deviceDefault: FeltUnits {
        Locale.current.measurementSystem == .us ? .imperial : .metric
    }

    var symbol: String { self == .imperial ? "F" : "C" }

    func degrees(_ f: Double) -> Int {
        Int((self == .imperial ? f : (f - 32) * 5 / 9).rounded())
    }

    func temp(_ f: Double) -> String { "\(degrees(f))°" }

    func speedNumber(_ mph: Double) -> Int {
        Int((self == .imperial ? mph : mph * 1.609344).rounded())
    }

    func speed(_ mph: Double) -> String {
        "\(speedNumber(mph)) \(self == .imperial ? "mph" : "km/h")"
    }

    func rain(_ inchesPerHour: Double) -> String {
        self == .imperial
            ? String(format: "%.2f in/hr", inchesPerHour)
            : String(format: "%.1f mm/hr", inchesPerHour * 25.4)
    }
}
