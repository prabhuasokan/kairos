import Foundation

/// The National Weather Service's Area Forecast Discussion: the forecasters' own notes on
/// why the weather is doing what it's doing. Written a few times a day by each local office.
struct ForecastDiscussion: Hashable {
    struct Section: Hashable {
        let title: String      // "KEY MESSAGES", "NEAR TERM /THROUGH FRIDAY/"
        let body: String
    }

    let id: String             // NWS product id; changes with every issue
    let office: String         // "OKX"
    let officeName: String     // "New York NY"
    let issued: Date
    let rawText: String
    let sections: [Section]
    /// Who wrote it: the US National Weather Service, or India's weather department for Chennai.
    var origin: Origin = .nws

    enum Origin: Hashable { case nws, imdChennai }

    /// The forecasters, as named to the reader and to the model.
    var sourceName: String {
        switch origin {
        case .nws: "National Weather Service \(officeName)"
        case .imdChennai: "India Meteorological Department, Chennai"
        }
    }

    /// The same notes at their source.
    var webURL: URL {
        switch origin {
        case .nws:
            // forecast.weather.gov, with the glossary links on
            URL(string: "https://forecast.weather.gov/product.php?site=NWS&issuedby=\(office)&product=AFD&format=ci&version=1&glossary=1&highlight=off")!
        case .imdChennai:
            IMDChennai.cityForecastURL
        }
    }

    var linkLabel: String {
        switch origin {
        case .nws: "Open on weather.gov"
        case .imdChennai: "Open the Chennai forecast (PDF)"
        }
    }

    /// The parts that explain the weather people feel: summary, key messages and the
    /// day-by-day reasoning. Aviation, marine, fire and the warnings list are left out.
    var essentials: String {
        let keep = ["KEY MESSAGE", "SYNOPSIS", "WHAT HAS CHANGED", "UPDATE", "DISCUSSION",
                    "NEAR TERM", "SHORT TERM", "LONG TERM", "OVERVIEW"]
        let drop = ["AVIATION", "MARINE", "HYDRO", "FIRE", "BEACH", "TIDE", "CLIMATE", "WATCHES",
                    "WARNINGS", "EQUIPMENT", "RIP", "PRELIMINARY", "PUBLIC"]
        return sections
            .filter { s in keep.contains { s.title.contains($0) } && !drop.contains { s.title.contains($0) } }
            .map { "\($0.title)\n\(Self.unwrapped($0.body))" }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    /// Joins the hard-wrapped lines of each paragraph back into one.
    static func unwrapped(_ text: String) -> String {
        text.components(separatedBy: "\n\n")
            .map { $0.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    // MARK: Parsing

    static func parse(id: String, office: String, issued: Date, text: String) -> ForecastDiscussion {
        let lines = text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        var officeName = office
        if let l = lines.first(where: { $0.hasPrefix("National Weather Service ") }) {
            officeName = String(l.dropFirst("National Weather Service ".count)).trimmingCharacters(in: .whitespaces)
        }

        var sections: [Section] = []
        var title: String?
        var body: [String] = []
        func close() {
            if let t = title {
                let b = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !b.isEmpty { sections.append(Section(title: t, body: b)) }
            }
            title = nil; body = []
        }
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Section heads look like ".KEY MESSAGES..." or ".NEAR TERM /THROUGH FRIDAY/..."
            if trimmed.hasPrefix("."), let r = trimmed.range(of: "...") , r.lowerBound > trimmed.index(after: trimmed.startIndex) {
                let head = String(trimmed[trimmed.index(after: trimmed.startIndex)..<r.lowerBound])
                if head == head.uppercased(), head.first?.isLetter == true {
                    close()
                    title = head.trimmingCharacters(in: .whitespaces)
                    let rest = trimmed[r.upperBound...].trimmingCharacters(in: .whitespaces)
                    if !rest.isEmpty { body.append(rest) }
                    continue
                }
            }
            if trimmed == "&&" || trimmed == "$$" { close(); continue }
            if title != nil { body.append(line) }
        }
        close()

        return ForecastDiscussion(id: id, office: office, officeName: officeName.capitalizedPlace,
                                  issued: issued, rawText: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                  sections: sections)
    }
}

private extension String {
    /// "New York NY" → "New York, NY"; "San Diego CA" → "San Diego, CA".
    var capitalizedPlace: String {
        let parts = split(separator: " ")
        guard let last = parts.last, last.count == 2, last == last.uppercased(), parts.count > 1 else { return self }
        return parts.dropLast().joined(separator: " ") + ", " + last
    }
}

/// Talks to api.weather.gov: which office covers a spot, then that office's latest discussion.
enum DiscussionService {
    enum Failure: Error { case notCovered, unavailable }

    private static let base = URL(string: "https://api.weather.gov")!
    private static var officeCache: [String: String] = [:]

    static func latest(latitude: Double, longitude: Double) async throws -> ForecastDiscussion {
        if IMDChennai.covers(latitude: latitude, longitude: longitude) { return try await IMDChennai.latest() }
        let office = try await office(latitude: latitude, longitude: longitude)

        struct List: Decodable { struct Item: Decodable { let id: String }; let graph: [Item]
            enum CodingKeys: String, CodingKey { case graph = "@graph" } }
        let list: List = try await get("products/types/AFD/locations/\(office)")
        guard let id = list.graph.first?.id else { throw Failure.unavailable }

        struct Product: Decodable { let id: String; let issuanceTime: Date; let productText: String }
        let p: Product = try await get("products/\(id)")
        return .parse(id: p.id, office: office, issued: p.issuanceTime, text: p.productText)
    }

    static func office(latitude: Double, longitude: Double) async throws -> String {
        let key = String(format: "%.3f,%.3f", latitude, longitude)
        if let o = officeCache[key] { return o }
        struct Point: Decodable { struct Props: Decodable { let cwa: String? }; let properties: Props }
        do {
            let p: Point = try await get("points/\(key)")
            guard let o = p.properties.cwa else { throw Failure.notCovered }
            officeCache[key] = o
            return o
        } catch Failure.unavailable {
            // The points endpoint 404s outside the US.
            throw Failure.notCovered
        }
    }

    private static func get<T: Decodable>(_ path: String) async throws -> T {
        var req = URLRequest(url: base.appending(path: path))
        // NWS asks every client to identify itself.
        req.setValue("Kairos weather app (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 15
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { throw Failure.unavailable }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(T.self, from: data)
    }
}
