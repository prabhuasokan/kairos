import Foundation

/// Every word and threshold the felt-weather engine uses, in one place to tune.
/// Grounded in established scales where they exist:
/// - warmth: our Feel number (apparent temperature with sun and wind chill)
/// - moisture: the dew-point comfort scale (what humid air actually feels like)
/// - wind: the Beaufort scale, in mph, plus gusts
/// - wet: precipitation type and intensity
/// - sun: irradiance on the ground (what "burns your skin")
enum FeltLexicon {

    struct Word {
        let word: String
        let salience: Double
        var isNoun = false
    }

    // MARK: Warmth (Feel, °F)

    static let warmthBands: [(below: Double, word: String)] = [
        (10, "frigid"), (25, "bitter"), (38, "cold"), (50, "chilly"), (60, "cool"),
        (67, "mild"), (75, "pleasant"), (83, "warm"), (92, "hot"), (100, "sweltering"),
        (.infinity, "scorching"),
    ]

    static func warmthIndex(_ feelF: Double) -> Int {
        warmthBands.firstIndex { feelF < $0.below } ?? warmthBands.count - 1
    }

    static func warmth(_ feelF: Double) -> Word {
        // Distance from a comfortable 70°F decides how much warmth dominates.
        Word(word: warmthBands[warmthIndex(feelF)].word, salience: min(1, abs(feelF - 70) / 28))
    }

    // MARK: Moisture (dew point, °F)

    static func moisture(dewF: Double, airF: Double, humidity: Double, wet: Bool) -> Word {
        switch dewF {
        case 70...: return Word(word: "oppressive", salience: 1.0)
        case 65..<70: return Word(word: "muggy", salience: 0.8)
        case 60..<65: return Word(word: "sticky", salience: 0.55)
        case 55..<60 where airF >= 65: return Word(word: "a little humid", salience: 0.25)
        default: break
        }
        if airF <= 55, humidity >= 0.85, !wet { return Word(word: "damp", salience: 0.4) }
        if dewF < 30, airF >= 50 { return Word(word: "dry", salience: 0.3) }
        return Word(word: "comfortable", salience: 0)
    }

    static func isDamp(airF: Double, humidity: Double) -> Bool { airF <= 55 && humidity >= 0.85 }

    // MARK: Wind (mph)

    /// Beaufort-based levels: 0 still … 6 howling.
    static let windLevels: [(below: Double, word: Word)] = [
        (4, Word(word: "still", salience: 0.05)),
        (8, Word(word: "light winds", salience: 0.08, isNoun: true)),
        (13, Word(word: "a gentle breeze", salience: 0.15, isNoun: true)),
        (19, Word(word: "breezy", salience: 0.45)),
        (25, Word(word: "windy", salience: 0.65)),
        (32, Word(word: "very windy", salience: 0.82)),
        (.infinity, Word(word: "howling", salience: 1.0)),
    ]

    static func windLevel(_ mph: Double) -> Int {
        windLevels.firstIndex { mph < $0.below } ?? windLevels.count - 1
    }

    static func isGusty(windMph: Double, gustMph: Double) -> Bool {
        gustMph >= 25 && gustMph - windMph >= 9
    }

    static func wind(windMph: Double, gustMph: Double, feelF: Double) -> Word {
        let level = windLevel(windMph)
        var w = windLevels[level].word
        if level == 0, feelF >= 82 { w = Word(word: "still", salience: 0.3) }     // airless heat
        if isGusty(windMph: windMph, gustMph: gustMph) {
            w = Word(word: level >= 4 ? w.word : "gusty", salience: max(w.salience, 0.6))
        }
        if feelF < 50 { w = Word(word: w.word, salience: min(1, w.salience * 1.2), isNoun: w.isNoun) }
        return w
    }

    // MARK: Sky

    /// 0 clear, 1 partly, 2 grey, 3 fog
    static func skyClass(sky: Sky, cloud: Double, wet: Bool) -> Int {
        if sky == .fog { return 3 }
        if wet || sky == .cloudy || cloud >= 0.8 { return 2 }
        if sky == .partlyCloudy || cloud >= 0.35 { return 1 }
        return 0
    }

    static func sky(skyClass: Int, isDay: Bool, wet: Bool) -> Word {
        let day = ["sunny", "partly sunny", "grey", "foggy"]
        let night = ["clear", "partly cloudy", "overcast", "foggy"]
        let dayS = [0.25, 0.1, 0.35, 0.75], nightS = [0.1, 0.05, 0.15, 0.75]
        let s = wet && skyClass < 3 ? 0 : (isDay ? dayS : nightS)[skyClass]
        return Word(word: (isDay ? day : night)[skyClass], salience: s)
    }

    // MARK: Wet

    /// 0 dry, 1 light, 2 steady, 3 heavy or dangerous
    static func wetLevel(_ kind: PrecipKind, inchesPerHour: Double) -> Int {
        switch kind {
        case .none: return 0
        case .drizzle: return 1
        case .rain: return inchesPerHour >= 0.3 ? 3 : 2
        case .snow: return inchesPerHour >= 0.1 ? 3 : (inchesPerHour < 0.02 ? 1 : 2)
        case .sleet, .storm: return 3
        }
    }

    static func wet(_ kind: PrecipKind, inchesPerHour: Double) -> Word {
        switch (kind, wetLevel(kind, inchesPerHour: inchesPerHour)) {
        case (.none, _): return Word(word: "dry", salience: 0)
        case (.drizzle, _): return Word(word: "drizzly", salience: 0.6)
        case (.rain, 3): return Word(word: "pouring", salience: 0.95)
        case (.rain, _): return Word(word: "rainy", salience: 0.78)
        case (.snow, 1): return Word(word: "flurries", salience: 0.7, isNoun: true)
        case (.snow, 3): return Word(word: "heavy snow", salience: 1.0, isNoun: true)
        case (.snow, _): return Word(word: "snowy", salience: 0.85)
        case (.sleet, _): return Word(word: "icy", salience: 1.0)
        case (.storm, _): return Word(word: "stormy", salience: 1.0)
        }
    }

    static func wetNoun(_ kind: PrecipKind) -> String {
        switch kind {
        case .none: "rain"
        case .drizzle: "drizzle"
        case .rain: "rain"
        case .snow: "snow"
        case .sleet: "sleet"
        case .storm: "storms"
        }
    }

    // MARK: Sun strength

    static func sun(irradiance ghi: Double, feelF: Double, isDay: Bool) -> Word {
        // Sun only earns a place in the headline when it's genuinely punishing.
        guard isDay else { return Word(word: "no sun", salience: 0, isNoun: true) }
        if ghi >= 750, feelF >= 88 { return Word(word: "harsh sun", salience: 0.65, isNoun: true) }
        if ghi >= 750, feelF >= 80 { return Word(word: "harsh sun", salience: 0.5, isNoun: true) }
        if ghi >= 600, feelF >= 65 { return Word(word: "strong sun", salience: 0.25, isNoun: true) }
        return Word(word: "soft sun", salience: 0, isNoun: true)
    }

    // MARK: Compounds
    //
    // One word that carries several dimensions at once. Checked in order; first match wins.

    struct Compound {
        let word: String
        /// Shown in italics under the headline so a newcomer knows what the word means.
        let meaning: String
        /// The ingredients, for the How Feel works page.
        let recipe: [String]
        let covers: Set<FeltKind>
        let test: (FeltInputs, FeltLevels) -> Bool
    }

    static let compounds: [Compound] = [
        Compound(word: "bone-chilling", meaning: "bitter cold with a cutting wind",
                 recipe: ["bitter", "windy"], covers: [.warmth, .wind]) { x, _ in
            x.feelF <= 20 && x.windMph >= 15 },
        Compound(word: "raw", meaning: "cold, damp and windy",
                 recipe: ["cold", "damp", "wind"], covers: [.warmth, .moisture, .wind]) { x, l in
            (32...50).contains(x.feelF) && (l.wet == 1 || l.wet == 2 || l.damp) && x.windMph >= 9 },
        Compound(word: "blustery", meaning: "chilly, with strong gusty wind",
                 recipe: ["chilly", "gusty"], covers: [.warmth, .wind]) { x, l in
            x.feelF <= 58 && (x.windMph >= 19 || l.gusty) && l.wet == 0 },
        Compound(word: "bleak", meaning: "cold, grey and dim",
                 recipe: ["cold", "grey"], covers: [.warmth, .sky]) { x, l in
            x.feelF < 40 && x.isDay && l.sky == 2 && l.wet == 0 && x.windMph < 13 },
        Compound(word: "dreary", meaning: "grey, damp and dull",
                 recipe: ["grey", "damp"], covers: [.sky, .moisture, .wet]) { x, l in
            (40...68).contains(x.feelF) && x.isDay && x.windMph < 13
                && (l.wet == 1 || (l.sky == 2 && x.humidity >= 0.8 && l.wet == 0)) },
        Compound(word: "frosty", meaning: "a still, clear night near freezing",
                 recipe: ["freezing", "clear", "still"], covers: [.warmth, .sky]) { x, l in
            !x.isDay && x.airF <= 34 && x.windMph < 8 && l.sky <= 1 && l.wet == 0 },
        Compound(word: "brisk", meaning: "cool, breezy and dry",
                 recipe: ["cool", "breezy", "dry"], covers: [.warmth, .wind, .moisture]) { x, l in
            (40...60).contains(x.feelF) && (10...24).contains(x.windMph) && x.dewF < 45 && l.wet == 0 },
        Compound(word: "crisp", meaning: "cool, dry and clear",
                 recipe: ["cool", "dry", "clear"], covers: [.warmth, .moisture, .sky]) { x, l in
            (38...62).contains(x.feelF) && x.dewF < 40 && l.sky <= 1 && x.windMph < 13 && l.wet == 0 },
        Compound(word: "sultry", meaning: "hot, humid and airless",
                 recipe: ["hot", "humid", "still"], covers: [.warmth, .moisture, .wind]) { x, l in
            x.feelF >= 82 && x.dewF >= 65 && x.windMph < 8 && l.wet == 0 },
        Compound(word: "steamy", meaning: "hot and humid, with rain",
                 recipe: ["hot", "humid", "rain"], covers: [.warmth, .moisture, .wet]) { x, l in
            x.feelF >= 78 && x.dewF >= 65 && (l.wet == 1 || l.wet == 2) },
        Compound(word: "soupy", meaning: "thick, humid fog",
                 recipe: ["humid", "foggy"], covers: [.sky, .moisture]) { x, l in
            l.sky == 3 && x.dewF >= 55 },
        Compound(word: "balmy", meaning: "warm and soft, with a light breeze",
                 recipe: ["warm", "a little humid", "soft breeze"], covers: [.warmth, .moisture, .wind]) { x, l in
            (72...84).contains(x.feelF) && (55..<65).contains(x.dewF) && (4...15).contains(x.windMph) && l.wet == 0 },
        Compound(word: "gorgeous", meaning: "mild, dry, clear and calm",
                 recipe: ["mild", "dry", "sunny", "calm"], covers: [.warmth, .moisture, .sky, .wind, .sun]) { x, l in
            (64...78).contains(x.feelF) && x.dewF < 58 && x.isDay && l.sky == 0 && x.windMph < 13 && l.wet == 0 },
    ]

    // MARK: Scales, for the How Feel works page (kept here so the page can't drift from the engine)

    static let moistureScale = ["dry", "comfortable", "a little humid", "sticky", "muggy", "oppressive"]
    static let skyScale = ["sunny", "partly sunny", "grey", "foggy"]
    static let wetScale = ["drizzly", "rainy", "pouring", "flurries", "snowy", "icy", "stormy"]
    static let sunScale = ["soft sun", "strong sun", "harsh sun"]

    /// Reading order in a two-part headline: "Sunny and cold", "Cold and windy", "Hot with harsh sun".
    static let order: [FeltKind] = [.sky, .warmth, .moisture, .wind, .wet, .sun]
}

/// The discrete levels compounds and trends reason about.
struct FeltLevels: Equatable {
    let warmth: Int
    let wind: Int
    let wet: Int
    let sky: Int
    let gusty: Bool
    let damp: Bool
    let isDay: Bool
}
