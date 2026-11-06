import Foundation

/// The front of the details card: each fact said the way a friend glancing out the window would.
/// Every line is chosen from the same levels the engine computes, so the plain words can never
/// disagree with the numbers on the back. Whimsy lives in the phrasing, never in the facts.
enum FeltPlainTalk {

    static func line(_ kind: FeltKind, _ x: FeltInputs, _ l: FeltLevels) -> String {
        let options: [String]
        switch kind {
        case .warmth: options = warmth(x, l)
        case .wind: options = wind(x, l)
        case .moisture: options = moisture(x, l)
        case .sky: options = sky(x, l)
        case .wet: options = wet(x, l)
        case .sun: options = sun(x, l)
        }
        return pick(options, kind: kind, date: x.date)
    }

    /// SF Symbol that matches the line (a moon at night, fog when it's foggy…).
    static func symbol(_ kind: FeltKind, _ x: FeltInputs, _ l: FeltLevels) -> String {
        switch kind {
        case .warmth: return "thermometer.medium"
        case .wind: return "wind"
        case .moisture: return "humidity"
        case .sky:
            switch l.sky {
            case 3: return "cloud.fog"
            case 2: return "cloud"
            case 1: return x.isDay ? "cloud.sun" : "cloud.moon"
            default: return x.isDay ? "sun.max" : "moon.stars"
            }
        case .wet:
            switch x.precip {
            case .none: return "umbrella"
            case .snow: return "snowflake"
            case .storm: return "cloud.bolt.rain"
            case .sleet: return "cloud.sleet"
            default: return "cloud.rain"
            }
        case .sun: return x.isDay ? "sun.max" : "moon"
        }
    }

    /// Same phrasing all day for a given row, a different one tomorrow: fresh, never random.
    private static func pick(_ options: [String], kind: FeltKind, date: Date) -> String {
        guard options.count > 1 else { return options.first ?? "" }
        let day = Int(date.timeIntervalSince1970 / 86_400)
        let k = FeltKind.allCases.firstIndex(of: kind) ?? 0
        return options[(day + k) % options.count]
    }

    // MARK: Rows

    private static func warmth(_ x: FeltInputs, _ l: FeltLevels) -> [String] {
        let base: [String] = switch l.warmth {
        case 0: ["Dangerously cold. Cover every inch.", "Cold that hurts any bare skin."]
        case 1: ["Hat, gloves, scarf, the works.", "Full winter gear."]
        case 2: ["Heavy coat weather.", "A proper winter coat."]
        case 3: ["Coat weather.", "Jacket and a warm layer."]
        case 4: ["Light jacket weather.", "A sweater or a light jacket."]
        case 5: ["Long sleeves are plenty.", "Sweater, not a coat."]
        case 6: ["T-shirt and done.", "Just right. Dress how you like."]
        case 7: ["Short-sleeve weather.", "Warm enough to skip a layer."]
        case 8: ["Hot. Dress light and find some shade.", "Hot out there. Keep it light."]
        case 9: ["Sweltering. Take it slow and drink water.", "Heavy heat. Stay out of the midday sun."]
        default: ["Dangerous heat. Stay out of the sun.", "Brutal heat. Stay cool and indoors if you can."]
        }
        let gap = x.feelF - x.airF
        let suffix = gap <= -4 ? " Colder than it reads." : gap >= 4 ? " Warmer than it reads." : ""
        return base.map { $0 + suffix }
    }

    private static func wind(_ x: FeltInputs, _ l: FeltLevels) -> [String] {
        if x.feelF < 50, l.wind >= 3 {
            return ["Cold wind that cuts right through you.", "The wind's got a real bite."]
        }
        if l.gusty, l.wind < 4 {
            return ["Gusty. It'll grab at your coat.", "Calm one minute, a shove the next."]
        }
        return switch l.wind {
        case 0: ["Not a breath of wind.", "Dead calm."]
        case 1: ["Barely a breath of wind.", "Hardly any wind."]
        case 2: ["A gentle breeze.", "A soft breeze, nothing more."]
        case 3: ["A breeze you'll notice.", "Breezy enough to feel."]
        case 4: ["Windy. Hold on to your hat.", "Properly windy."]
        case 5: ["Very windy. Umbrellas will flip.", "Strong wind. Lean into it."]
        default: ["Howling wind. Hard to walk into.", "Wild wind. Stay clear of loose things."]
        }
    }

    private static func moisture(_ x: FeltInputs, _ l: FeltLevels) -> [String] {
        switch x.dewF {
        case 70...: return ["Oppressive. Like breathing through a warm towel.", "Thick, heavy air. You'll be damp in minutes."]
        case 65..<70: return ["Muggy. You'll feel it on your skin.", "Muggy air that hangs on you."]
        case 60..<65: return ["Sticky. Expect to sweat a little.", "A sticky kind of air."]
        case 55..<60 where x.airF >= 65: return ["A little humid.", "Slightly humid, still comfortable."]
        default: break
        }
        if l.damp, l.wet == 0 { return ["Damp air that gets into your bones.", "A damp chill hangs in the air."] }
        if l.wet > 0, x.airF <= 55 { return ["Wet and clammy.", "Cold and wet. It soaks in."] }
        if x.dewF < 30, x.airF >= 50 { return ["Dry air. Your lips will notice.", "Very dry air."] }
        if x.dewF < 30 { return ["Crisp, dry air.", "Dry, clean air."] }
        return ["The air feels fresh.", "Comfortable air."]
    }

    private static func sky(_ x: FeltInputs, _ l: FeltLevels) -> [String] {
        switch (l.sky, x.isDay) {
        case (3, _): return ["Fog's swallowed the view.", "Thick fog. Far things go soft and grey."]
        case (2, true): return ["A grey lid on the sky.", "Overcast and flat."]
        case (2, false): return ["A cloudy night, no stars.", "Low clouds overhead."]
        case (1, true): return ["Sun and clouds taking turns.", "Some sun, some cloud."]
        case (1, false): return ["A few clouds, a few stars.", "Patchy clouds tonight."]
        case (_, true): return ["Blue all the way up.", "Clear skies."]
        default: return ["Clear night. Stars if you look up.", "A clear, open sky tonight."]
        }
    }

    private static func wet(_ x: FeltInputs, _ l: FeltLevels) -> [String] {
        switch (x.precip, l.wet) {
        case (.none, _):
            return x.precipChance >= 0.3
                ? ["Dry for now, but rain's possible.", "Dry, though it might not last."]
                : ["Dry. Leave the umbrella at home.", "No umbrella needed."]
        case (.drizzle, _): return ["Light drizzle. A hood will do.", "Just a drizzle."]
        case (.rain, 3): return ["Pouring. Skip the umbrella, wear a raincoat.", "Heavy rain. You'll get soaked."]
        case (.rain, _): return ["Steady rain. Bring an umbrella.", "Raining. Umbrella time."]
        case (.snow, 1): return ["A few flurries in the air.", "Light flurries."]
        case (.snow, 3): return ["Heavy snow. Stay in if you can.", "Coming down hard. Roads will be bad."]
        case (.snow, _): return ["Snowing. Watch your step.", "Steady snow."]
        case (.sleet, _): return ["Icy. Sidewalks will be slick.", "Freezing rain. Careful out there."]
        case (.storm, _): return ["Thunderstorms. Stay indoors if you can.", "Stormy. Thunder and heavy rain."]
        }
    }

    private static func sun(_ x: FeltInputs, _ l: FeltLevels) -> [String] {
        guard x.isDay else { return ["The sun's long gone.", "No sun until morning."] }
        if x.uv >= 8 || (x.irradiance >= 750 && x.feelF >= 80) {
            return ["Harsh sun. Sunscreen, seriously.", "Fierce sun. Cover up or burn."]
        }
        if x.irradiance >= 600, x.feelF >= 65 { return ["Strong sun. Sunglasses weather.", "Bright, strong sun."] }
        if l.sky >= 2 { return ["The sun's hiding behind the clouds.", "No real sun today."] }
        if x.sunElevation < 15 { return ["Low sun, long shadows.", "A low, slanting sun."] }
        return ["Soft sun, easy on the eyes.", "Gentle sunshine."]
    }
}
