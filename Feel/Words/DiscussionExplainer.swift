import Foundation
import FoundationModels

/// The forecasters' notes, retold for someone who isn't a meteorologist.
struct WhyStory: Hashable {
    struct Change: Hashable { let when: String; let what: String }
    var headline: String
    var why: String
    var changes: [Change]
    var heads: String?          // anything worth being careful about
    /// True when Apple Intelligence wrote it; false for the lightly translated summary.
    var byModel: Bool
}

@Generable
struct WhyStoryDraft {
    @Guide(description: "One short sentence giving the big picture for this place over the next day or two, in everyday words. No jargon.")
    var headline: String

    @Guide(description: "Two or three short sentences explaining WHY the weather is like this right now: what kind of air is over us, where it came from, and what is pushing it around. Explain any weather idea simply, as if to a curious friend. No jargon or abbreviations.")
    var why: String

    @Guide(description: "What changes next, in time order. Two to four items.")
    var changes: [WhyChangeDraft]

    @Guide(description: "One short sentence about anything worth being careful about, like heavy rain, flooding, strong wind, heat or ice. Empty if there is nothing.")
    var heads: String
}

@Generable
struct WhyChangeDraft {
    @Guide(description: "When, in plain words, such as 'Tonight', 'Friday afternoon' or 'This weekend'.")
    var when: String
    @Guide(description: "What changes then, in one short everyday sentence.")
    var what: String
}

enum DiscussionExplainer {
    /// Whether this phone can write the plain-words version itself.
    static var canExplain: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    /// Streams the retelling as it's written, then returns the finished story.
    /// Falls back to a lightly translated summary when the on-device model isn't available.
    static func explain(_ d: ForecastDiscussion, place: String, feelsNow: String?,
                        onPartial: @MainActor (WhyStory) -> Void) async -> WhyStory {
        guard canExplain else { return summary(d) }

        let instructions = """
        You explain official weather forecasters' notes to people who are not weather experts. \
        Write in plain, warm, everyday language with short sentences. \
        Never use jargon or abbreviations: no "trough", "ridge", "shortwave", "fropa", "QPF", "CAMs", "LLJ", \
        "advection", "boundary layer", "thermal gradient", "guidance", or model names. \
        \(d.origin == .imdChennai ? Self.indiaGuide : Self.usGuide) \
        Stay faithful to the discussion: never invent details, numbers or times it does not give. \
        Keep the forecasters' timing exactly (when something starts, peaks and ends), and describe warmth \
        the way they do (if they say mild or unseasonably warm, don't call it cool). \
        Focus on what matters for \(place).
        """

        var limit = 6000
        for _ in 0..<3 {
            let notes = String(plain(d.essentials).prefix(limit))
            var prompt = "Here are today's forecast notes from \(d.sourceName).\n\n\(notes)\n\n"
            if let feelsNow { prompt += "Right now in \(place) it feels \(feelsNow).\n\n" }
            prompt += "Explain it for someone in \(place): why the weather is the way it is, and what is expected to change."

            do {
                let session = LanguageModelSession(instructions: instructions)
                let stream = session.streamResponse(to: prompt, generating: WhyStoryDraft.self,
                                                    options: GenerationOptions(temperature: 0.2))
                for try await snapshot in stream {
                    let p = snapshot.content
                    await onPartial(WhyStory(
                        headline: p.headline ?? "",
                        why: p.why ?? "",
                        changes: (p.changes ?? []).compactMap { c in
                            guard let w = c.when, let x = c.what else { return nil }
                            return .init(when: w, what: x)
                        },
                        heads: nil, byModel: true))
                }
                let final = try await stream.collect().content
                let heads = final.heads.trimmingCharacters(in: .whitespacesAndNewlines)
                return WhyStory(headline: final.headline, why: final.why,
                                changes: final.changes.prefix(4).map { .init(when: $0.when, what: $0.what) },
                                heads: heads.isEmpty ? nil : heads, byModel: true)
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                limit = limit * 2 / 3      // a long discussion; try with less of it
            } catch {
                print("Explainer:", error)
                break
            }
        }
        return summary(d)
    }

    private static let usGuide = """
        If an idea matters, say what it means in simple words (a "cold front" is the edge of cooler, drier air pushing in).
        """

    /// India's bulletins are terser and built around the sea: say what the storm words mean, and
    /// keep to what each part of the bulletin actually says.
    private static let indiaGuide = """
        These notes are from India's weather department. Everyday weather words are fine: rain, thunderstorm, \
        lightning, cyclone, monsoon. Say what the technical ones mean: a "depression" or "deep depression" is a \
        large spinning storm over the sea that is weaker than a cyclone and can grow into one; a "cyclonic storm" \
        is a cyclone; a "cyclonic circulation" is air slowly turning high above the ground; a "trough" is a long \
        band of low pressure where cloud and rain gather. \
        The reason for the weather must come only from the SYNOPSIS part: name the weather system, say roughly \
        how far it is from Chennai if the notes say, where it is heading, and where and when it is expected to \
        reach land. If there is no SYNOPSIS part, say only what the forecast says. Never give a reason for the \
        temperature. Do not mention cold fronts, or cooler or drier air. \
        The forecast is written one whole day at a time: use the day's name alone, such as "Wednesday", and never \
        add "morning", "evening" or "night". Mention every day that carries a warning. Temperatures are in Celsius.
        """

    /// Without the on-device model: the forecasters' own key points, with the jargon swapped out.
    static func summary(_ d: ForecastDiscussion) -> WhyStory {
        let byTitle = { (key: String) in d.sections.first { $0.title.contains(key) }.map { ForecastDiscussion.unwrapped($0.body) } }
        let keyMessages = byTitle("KEY MESSAGES")
        let points = (keyMessages ?? "")
            .components(separatedBy: "\n\n")
            .map { $0.replacingOccurrences(of: #"^\d\)\s*"#, with: "", options: .regularExpression) }
            .filter { !$0.isEmpty }
            .map(plain)

        let reason = (byTitle("SYNOPSIS") ?? byTitle("KEY MESSAGE 1") ?? byTitle("DISCUSSION") ?? byTitle("NEAR TERM") ?? "")
            .components(separatedBy: "\n\n").first.map(plain) ?? ""

        return WhyStory(headline: points.first ?? firstSentence(reason),
                        why: reason,
                        changes: points.dropFirst().map { .init(when: "", what: $0) },
                        heads: nil, byModel: false)
    }

    private static func firstSentence(_ s: String) -> String {
        s.split(separator: ".", maxSplits: 1).first.map { String($0) + "." } ?? s
    }

    /// Spells out the shorthand forecasters use, so both the model and people read it easily.
    static func plain(_ s: String) -> String {
        let swaps: [(String, String)] = [
            ("fropa", "cold front passing"), ("FROPA", "cold front passing"),
            ("QPF", "rain amounts"), ("PoPs", "rain chances"), ("PoP", "rain chance"),
            ("LLJ", "low-level jet of wind"), ("CAMs", "high-detail computer models"), ("CAM", "high-detail model"),
            ("WPC", "the national Weather Prediction Center"), ("SPC", "the national Storm Prediction Center"),
            ("WAA", "warm air flowing in"), ("CAA", "cold air flowing in"),
            ("sfc", "surface"), ("Td", "dew point"),
            ("hi-res", "high-detail"), ("tstms", "thunderstorms"), ("tstm", "thunderstorm"),
            ("aftn", "afternoon"), ("eve", "evening"), ("ovnt", "overnight"),
            ("S CT", "southern Connecticut"), ("LoHud", "Lower Hudson"),
        ]
        var out = s
        for (a, b) in swaps {
            out = out.replacingOccurrences(of: "\\b\(NSRegularExpression.escapedPattern(for: a))\\b", with: b,
                                           options: .regularExpression)
        }
        return out
    }
}
