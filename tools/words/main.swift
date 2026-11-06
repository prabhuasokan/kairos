import Foundation

// Runs FeltEngine over a year of real hourly weather and writes what it says for every hour.
// Built and run by tools/words/run.sh. Usage: words <data.json> <out.json>

struct InHour: Decodable {
    let t: Double, airC: Double, rh: Double, windMS: Double, gustMS: Double
    let dir: Double?, cloud: Double, precipMM: Double, snowCM: Double, code: Int
}
struct InRegion: Decodable {
    let id: String, name: String, lat: Double, lon: Double, tz: String
    let hours: [InHour]
}
struct OutHour: Encodable {
    let t: Double
    let headline: String
    let trend: String?
    let compound: String?
    let warmth: Int
    let evidence: [String]
    let facts: [String]
    let dims: [String]
}
struct OutRegion: Encodable {
    let id: String, name: String, tz: String
    let hours: [OutHour]
}

/// WMO weather code → our sky + explicit precipitation type.
func classify(_ h: InHour) -> (Sky, PrecipKind?) {
    switch h.code {
    case 0, 1: return (.clear, h.precipMM > 0.1 ? nil : PrecipKind.none)
    case 2: return (.partlyCloudy, h.precipMM > 0.1 ? nil : PrecipKind.none)
    case 3: return (.cloudy, h.precipMM > 0.1 ? nil : PrecipKind.none)
    case 45, 48: return (.fog, PrecipKind.none)
    case 51, 53, 55:
        // The archive reports trace drizzle constantly; only count it when something measurable falls.
        return h.precipMM >= 0.1 ? (.rain, .drizzle) : (.cloudy, PrecipKind.none)
    case 56, 57, 66, 67: return (.rain, .sleet)
    case 61, 63, 65, 80, 81, 82: return (.rain, nil)
    case 71, 73, 75, 77, 85, 86: return (.snow, .snow)
    case 95, 96, 99: return (.storm, .storm)
    default: return (.cloudy, nil)
    }
}

let args = CommandLine.arguments
let region = try JSONDecoder().decode(InRegion.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))

let samples: [HourSample] = region.hours.map { h in
    let (sky, kind) = classify(h)
    let el = SolarPosition.elevation(at: Date(timeIntervalSince1970: h.t), latitude: region.lat, longitude: region.lon)
    let ghi = SolarPosition.irradiance(elevationDegrees: el, cloudCover: h.cloud)
    return HourSample(
        date: Date(timeIntervalSince1970: h.t),
        airC: h.airC, humidity: h.rh, windMS: h.windMS, gustMS: h.gustMS,
        cloudCover: h.cloud,
        uvIndex: Int((ghi * 0.0115).rounded()),          // archive has no UV; estimate from sunlight
        precipChance: h.precipMM > 0.1 ? 1 : 0,
        precipMMPerHour: h.precipMM,
        sky: sky,
        windFromDegrees: h.dir,
        precipKind: kind
    )
}

let tz = TimeZone(identifier: region.tz)!
var out: [OutHour] = []
out.reserveCapacity(samples.count)
for i in samples.indices {
    let f = FeltEngine.describe(hours: samples, at: i, latitude: region.lat, longitude: region.lon, timeZone: tz)
    let warmth = f.dimensions.first { $0.kind == .warmth }!
    out.append(OutHour(
        t: region.hours[i].t,
        headline: f.headline, trend: f.trend, compound: f.compound,
        warmth: FeltLexicon.warmthBands.firstIndex { $0.word == warmth.word } ?? 0,
        evidence: f.evidence.map(\.short),
        facts: f.facts.map(\.text),
        dims: f.dimensions.map { "\($0.kind.rawValue): \($0.word) \(String(format: "%.2f", $0.salience))" }
    ))
}

let enc = JSONEncoder()
try enc.encode(OutRegion(id: region.id, name: region.name, tz: region.tz, hours: out))
    .write(to: URL(fileURLWithPath: args[2]))
print("\(region.id): \(out.count) hours described")
