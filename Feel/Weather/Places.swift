import Foundation
import CoreLocation

/// A place you can pick: every region we've painted, at a representative spot.
/// (Kept in step with art/cities/*.json; the region circles there decide which paintings show.)
struct Place: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let timeZoneID: String

    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    static let painted: [Place] = [
        Place(id: "manhattan", name: "Manhattan", subtitle: "New York",
              latitude: 40.7580, longitude: -73.9855, timeZoneID: "America/New_York"),
        Place(id: "nyc", name: "Brooklyn", subtitle: "Greater New York",
              latitude: 40.6782, longitude: -73.9442, timeZoneID: "America/New_York"),
        Place(id: "sf", name: "San Francisco", subtitle: "California",
              latitude: 37.7620, longitude: -122.4400, timeZoneID: "America/Los_Angeles"),
        Place(id: "bayarea", name: "Bay Area", subtitle: "Palo Alto · Mountain View · Sunnyvale",
              latitude: 37.3688, longitude: -122.0363, timeZoneID: "America/Los_Angeles"),
        Place(id: "lajolla", name: "La Jolla", subtitle: "San Diego coast",
              latitude: 32.8450, longitude: -117.2650, timeZoneID: "America/Los_Angeles"),
        Place(id: "sandiego", name: "San Diego", subtitle: "Downtown and inland",
              latitude: 32.7157, longitude: -117.1611, timeZoneID: "America/Los_Angeles"),
        Place(id: "phoenix", name: "Phoenix", subtitle: "Arizona · Valley of the Sun",
              latitude: 33.4484, longitude: -112.0740, timeZoneID: "America/Phoenix"),
        Place(id: "chennai", name: "Chennai", subtitle: "Tamil Nadu, India",
              latitude: 13.0475, longitude: 80.2824, timeZoneID: "Asia/Kolkata"),
    ]
}

/// Which place the app shows: wherever you are, or one you picked. Remembered across launches.
enum PlaceChoice: Hashable {
    case current
    case place(Place)

    private static let key = "placeChoice"

    static func load() -> PlaceChoice {
        guard let id = UserDefaults.standard.string(forKey: key),
              let p = Place.painted.first(where: { $0.id == id }) else { return .current }
        return .place(p)
    }

    func save() {
        switch self {
        case .current: UserDefaults.standard.removeObject(forKey: Self.key)
        case .place(let p): UserDefaults.standard.set(p.id, forKey: Self.key)
        }
    }

    var isCurrent: Bool { if case .current = self { return true } else { return false } }
}
