import Foundation
import PDFKit

/// Chennai's "Why": the India Meteorological Department's Regional Meteorological Centre, Chennai.
/// Its forecasters publish two short bulletins each day as PDFs at fixed addresses:
///   - the regional daily weather report, whose "synoptic feature" paragraphs say what is driving
///     the weather (a depression in the Bay of Bengal, a trough, the monsoon's progress);
///   - the forecast for Chennai city and neighbourhood, day by day for a week, with warnings.
/// We read the text out of both and shape it like a forecast discussion, so the Why card can
/// retell it the same way it retells the US notes.
enum IMDChennai {
    static let regionalReportURL = URL(string: "https://mausam.imd.gov.in/chennai/mcdata/rdwr.pdf")!
    static let cityForecastURL = URL(string: "https://mausam.imd.gov.in/chennai/mcdata/chn_fcst_mng.pdf")!

    /// Chennai city and its neighbourhood, which is what the city forecast is written for.
    static func covers(latitude: Double, longitude: Double) -> Bool {
        abs(latitude - 13.05) < 0.45 && abs(longitude - 80.20) < 0.45
    }

    static func latest() async throws -> ForecastDiscussion {
        async let regional = text(of: regionalReportURL)
        async let city = text(of: cityForecastURL)
        // Either bulletin alone still makes a useful card; with neither there is nothing to say.
        let (r, c) = (try? await regional, try? await city)
        guard let d = discussion(regional: r, city: c) else { throw DiscussionService.Failure.unavailable }
        return d
    }

    private static func text(of url: URL) async throws -> String {
        var req = URLRequest(url: url)
        req.setValue("Kairos weather app (iOS)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 25
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let text = PDFDocument(data: data)?.string, !text.isEmpty else {
            throw DiscussionService.Failure.unavailable
        }
        return text
    }

    // MARK: Reading the bulletins

    struct Day: Hashable {
        let date: Date?
        let label: String          // "Monday 16 November"
        let high: String           // "30-31"
        let low: String
        let weather: String
        let warning: String?
    }

    /// Builds the discussion from whichever bulletins arrived. Nil when neither has anything usable.
    static func discussion(regional: String?, city: String?) -> ForecastDiscussion? {
        let why = regional.flatMap(synopticFeature)
        let days = city.map(cityDays) ?? []
        guard why != nil || !days.isEmpty else { return nil }

        var sections: [ForecastDiscussion.Section] = []
        if let why {
            sections.append(.init(title: "SYNOPSIS", body: why))
        }
        if !days.isEmpty {
            // One short paragraph per day, the way the US notes list their key messages.
            sections.append(.init(title: "KEY MESSAGES FOR CHENNAI CITY AND NEIGHBOURHOOD",
                                  body: days.map(line).joined(separator: "\n\n")))
        }

        let stamp = [city, regional].compactMap { $0 }.compactMap(issue).first
        var raw: [String] = []
        if let why { raw.append("WHAT IS DRIVING THE WEATHER\n\n\(why)") }
        if !days.isEmpty {
            raw.append("FORECAST FOR CHENNAI CITY AND NEIGHBOURHOOD\n\n" + days.map(line).joined(separator: "\n\n"))
        }
        var d = ForecastDiscussion(id: "IMD-CHENNAI-\(stamp?.id ?? "undated")", office: "IMD",
                                   officeName: "Chennai", issued: stamp?.date ?? Date(),
                                   rawText: raw.joined(separator: "\n\n\n"), sections: sections)
        d.origin = .imdChennai
        return d
    }

    private static func line(_ d: Day) -> String {
        var s = "\(d.label): \(d.weather) High \(d.high)°C, low \(d.low)°C."
        if let w = d.warning { s += " Warning: \(w)" }
        return s
    }

    /// The paragraphs under "SYNOPTIC METEOROLOGICAL FEATURE", joined back into flowing text.
    static func synopticFeature(_ text: String) -> String? {
        guard let start = text.range(of: #"SYNOPTIC\s+METEOROLOGICAL\s+FEATURES?\s*:?"#,
                                     options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = text[start.upperBound...]
        // It runs until the next heading: the forecast table, a numbered part, or the warnings.
        let end = rest.range(of: #"\n\s*(RAINFALL FORECAST|III\)|FORECAST\s*&|HEAVY RAINFALL|WEATHER FORECAST)"#,
                             options: [.regularExpression, .caseInsensitive])?.lowerBound ?? rest.endIndex
        var paragraphs: [String] = []
        var current = ""
        for raw in rest[..<end].components(separatedBy: "\n") {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.isEmpty { continue }
            current += (current.isEmpty ? "" : " ") + l
            // A paragraph ends on a full stop at the end of a line that stops short of the margin.
            if l.hasSuffix(".") && l.count < 90 { paragraphs.append(current); current = "" }
        }
        if !current.isEmpty { paragraphs.append(current) }
        let out = paragraphs.joined(separator: "\n\n")
            .replacingOccurrences(of: "northnorthwest", with: "north-northwest")
            .replacingOccurrences(of: "southsoutheast", with: "south-southeast")
        return out.count > 40 ? String(out.prefix(4000)) : nil
    }

    /// "Day 3 (18.11.2026) 30-31 23-24 Sky condition … in some areas. Thunderstorm and Lightning."
    static func cityDays(_ text: String) -> [Day] {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        guard let re = try? NSRegularExpression(
            pattern: #"Day\s*(\d)\s*\((\d{1,2})\.(\d{1,2})\.(\d{4})\)\s*(\d{1,2}\s*-\s*\d{1,2})\s+(\d{1,2}\s*-\s*\d{1,2})\s+(.*?)(?=Day\s*\d\s*\(|Note\s*:|Legends?\s*:|$)"#,
            options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = flat as NSString
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = india
        let names = DateFormatter()
        names.locale = Locale(identifier: "en_US_POSIX")
        names.timeZone = india
        names.dateFormat = "EEEE d MMMM"

        var days: [Day] = []
        for m in re.matches(in: flat, range: NSRange(location: 0, length: ns.length)) {
            let g = { (i: Int) in ns.substring(with: m.range(at: i)).trimmingCharacters(in: .whitespaces) }
            let date = cal.date(from: DateComponents(year: Int(g(4)), month: Int(g(3)), day: Int(g(2)), hour: 12))
            // The weather is the first two sentences (sky, then rain); anything after is the warning column.
            let body = g(7).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            var sentences = body.components(separatedBy: ". ").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let weather = sentences.prefix(2).map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
            sentences.removeFirst(min(2, sentences.count))
            var warning = sentences.joined(separator: ". ").trimmingCharacters(in: CharacterSet(charactersIn: " ."))
            if warning.uppercased() == "NIL" { warning = "" }
            let w = weather.replacingOccurrences(of: " NIL.", with: ".").replacingOccurrences(of: " NIL", with: "")
            guard !w.isEmpty else { continue }
            days.append(Day(date: date, label: date.map(names.string) ?? "Day \(g(1))",
                            high: g(5).replacingOccurrences(of: " ", with: ""),
                            low: g(6).replacingOccurrences(of: " ", with: ""),
                            weather: w, warning: warning.isEmpty ? nil : warning + "."))
        }
        return days
    }

    /// "DATE: 16.11.2026 … Time of issue: 1400 Hrs IST"
    static func issue(_ text: String) -> (id: String, date: Date)? {
        guard let re = try? NSRegularExpression(
            pattern: #"DATE\s*:\s*(\d{1,2})[.\-/](\d{1,2})[.\-/](\d{4}).{0,80}?Time of issue\s*:\s*(\d{2})\s*:?\s*(\d{2})"#,
            options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: min(ns.length, 3000))) else { return nil }
        let n = { (i: Int) in Int(ns.substring(with: m.range(at: i))) }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = india
        guard let date = cal.date(from: DateComponents(year: n(3), month: n(2), day: n(1), hour: n(4), minute: n(5)))
        else { return nil }
        return ("\(Int(date.timeIntervalSince1970))", date)
    }

    private static let india = TimeZone(identifier: "Asia/Kolkata")!
}
