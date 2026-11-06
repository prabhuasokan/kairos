import UIKit
import SwiftUI

enum Season: String, CaseIterable {
    case winter, spring, summer, autumn

    static func of(_ date: Date, latitude: Double) -> Season {
        let m = Calendar.current.component(.month, from: date)
        let north: Season = switch m {
        case 12, 1, 2: .winter
        case 3, 4, 5: .spring
        case 6, 7, 8: .summer
        default: .autumn
        }
        guard latitude < 0 else { return north }
        return switch north { case .winter: .summer; case .summer: .winter; case .spring: .autumn; case .autumn: .spring }
    }

    /// Nearest seasons first, for fallback.
    var neighbours: [Season] {
        switch self {
        case .winter: [.autumn, .spring, .summer]
        case .spring: [.summer, .autumn, .winter]
        case .summer: [.spring, .autumn, .winter]
        case .autumn: [.winter, .spring, .summer]
        }
    }
}

enum TimeOfDay: String {
    case dawn, day, dusk, night

    static func of(_ date: Date, elevation: Double) -> TimeOfDay {
        if elevation < -6 { return .night }
        if elevation < 8 {
            return Calendar.current.component(.hour, from: date) < 12 ? .dawn : .dusk
        }
        return .day
    }

    /// Light that reads similar enough to stand in.
    var neighbours: [TimeOfDay] {
        switch self {
        case .dawn: [.dusk]
        case .dusk: [.dawn]
        case .day, .night: []
        }
    }
}

extension Sky {
    /// Skies that read similar enough to stand in, best first.
    var neighbours: [Sky] {
        switch self {
        case .clear: [.partlyCloudy]
        case .partlyCloudy: [.clear, .cloudy]
        case .cloudy: [.partlyCloudy, .fog]
        case .fog: [.cloudy]
        case .rain: [.storm, .cloudy]
        case .storm: [.rain]
        case .snow: [.cloudy]
        }
    }
}

/// Where each city's paintings apply. Loaded from Scenes/regions.json, which the art
/// script writes from art/cities/*.json, so the two never drift apart.
struct SceneCity: Decodable {
    struct Circle: Decodable { let lat: Double; let lon: Double; let radiusKm: Double }
    let id: String
    let regions: [Circle]
    /// Sibling sets to borrow from before the generic set (La Jolla → greater San Diego).
    let fallbacks: [String]?

    static let all: [SceneCity] = {
        guard let url = Bundle.main.url(forResource: "regions", withExtension: "json")
                ?? Bundle.main.url(forResource: "regions", withExtension: "json", subdirectory: "Scenes"),
              let data = try? Data(contentsOf: url),
              let cities = try? JSONDecoder().decode([SceneCity].self, from: data) else { return [] }
        return cities
    }()

    /// The most specific region containing this point: the smallest circle wins,
    /// so Manhattan beats greater NYC and La Jolla beats greater San Diego.
    static func containing(latitude: Double, longitude: Double) -> SceneCity? {
        var best: (SceneCity, Double)?
        for city in all {
            for c in city.regions where distanceKm(latitude, longitude, c.lat, c.lon) <= c.radiusKm {
                if c.radiusKm < (best?.1 ?? .infinity) { best = (city, c.radiusKm) }
            }
        }
        return best?.0
    }

    private static func distanceKm(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = Double.pi / 180
        let dLat = (lat2 - lat1) * r, dLon = (lon2 - lon1) * r
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * r) * cos(lat2 * r) * sin(dLon / 2) * sin(dLon / 2)
        return 6371 * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

/// Picks the painting for an hour.
/// Your city's set first (exact match, then the closest stand-in that keeps the same light),
/// then the landmark-free generic set, else nil and the app paints procedurally.
enum SceneLibrary {
    static let genericCity = "generic"
    private static let cache = NSCache<NSString, UIImage>()

    /// Which scene sets to try, in order: your region, its siblings, then generic.
    static func setChain(latitude: Double, longitude: Double) -> [String] {
        guard let city = SceneCity.containing(latitude: latitude, longitude: longitude) else { return [genericCity] }
        return [city.id] + (city.fallbacks ?? []) + [genericCity]
    }

    static func scene(for hour: HourSample, latitude: Double, longitude: Double) -> (name: String, image: UIImage)? {
        let el = SolarPosition.elevation(at: hour.date, latitude: latitude, longitude: longitude)
        let season = Season.of(hour.date, latitude: latitude)
        let time = TimeOfDay.of(hour.date, elevation: el)

        for c in setChain(latitude: latitude, longitude: longitude) {
            // Order matters: sky and light matter more than season.
            for t in [time] + time.neighbours {
                for k in [hour.sky] + hour.sky.neighbours {
                    for s in [season] + season.neighbours {
                        let n = "\(c)_\(s.rawValue)_\(t.rawValue)_\(k.rawValue)"
                        if let img = image(named: n) { return (n, img) }
                    }
                }
            }
        }
        return nil
    }

    // MARK: Dial colors

    private static var colorCache: [String: UIColor] = [:]

    /// One color that carries an hour's mood: its painting's average over the sky and middle band
    /// (the dark foreground left out), or a color for its light when there's no painting.
    static func dialColor(for hour: HourSample, latitude: Double, longitude: Double) -> Color {
        if let s = scene(for: hour, latitude: latitude, longitude: longitude) {
            if let c = colorCache[s.name] { return Color(uiColor: c) }
            let c = averageColor(s.image) ?? .gray
            colorCache[s.name] = c
            return Color(uiColor: c)
        }
        let el = SolarPosition.elevation(at: hour.date, latitude: latitude, longitude: longitude)
        switch el {
        case ..<(-6): return Color(red: 0.17, green: 0.2, blue: 0.32)
        case ..<6: return Color(red: 0.78, green: 0.5, blue: 0.36)
        default: return hour.cloudCover > 0.7 ? Color(red: 0.6, green: 0.64, blue: 0.7) : Color(red: 0.48, green: 0.65, blue: 0.84)
        }
    }

    private static func averageColor(_ image: UIImage) -> UIColor? {
        guard let cg = image.cgImage else { return nil }
        let band = CGRect(x: 0, y: 0, width: cg.width, height: Int(Double(cg.height) * 0.6))
        guard let top = cg.cropping(to: band) else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(top, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        // Lift it a touch: averages of paintings come out muddier than the paintings feel.
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        let raw = UIColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        raw.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return UIColor(hue: h, saturation: min(1, s * 1.35), brightness: min(1, b * 1.15), alpha: 1)
    }

    private static func image(named n: String) -> UIImage? {
        if let hit = cache.object(forKey: n as NSString) { return hit }
        var url: URL?
        for ext in ["heic", "jpg"] {
            url = Bundle.main.url(forResource: n, withExtension: ext)
                ?? Bundle.main.url(forResource: n, withExtension: ext, subdirectory: "Scenes")
            if url != nil { break }
        }
        guard let url, let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(img, forKey: n as NSString)
        return img
    }
}
