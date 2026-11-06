import SwiftUI

/// "Why is it like this?" The forecasters' discussion for this place, retold in plain words,
/// with their own text kept whole at the very end.
struct WhyCard: View {
    let place: String
    let latitude: Double
    let longitude: Double
    let feelsNow: String?

    enum Phase { case loading, ready(ForecastDiscussion), notCovered, failed }
    @State private var phase: Phase = .loading
    @State private var story: WhyStory?
    @State private var writing = false
    @State private var showRaw = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                switch phase {
                case .loading:
                    waiting("Reading the forecasters’ notes…")
                case .notCovered:
                    note("The National Weather Service writes these notes for places in the United States. There isn’t one for here.")
                case .failed:
                    note("Couldn’t reach the National Weather Service just now. Try again in a little while.")
                case .ready(let d):
                    explanation(d)
                    raw(d)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .task(id: "\(latitude),\(longitude)") { await load() }
    }

    // MARK: Pieces

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Why")
                .font(.system(size: 54, weight: .regular, design: .serif))
            Text("What the forecasters say about \(place), in everyday words.")
                .font(.system(.title3, design: .serif).italic())
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func explanation(_ d: ForecastDiscussion) -> some View {
        if let s = story, !s.headline.isEmpty {
            VStack(alignment: .leading, spacing: 22) {
                Text(s.headline)
                    .font(.system(.title, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)

                if !s.why.isEmpty {
                    block("Why it’s like this") {
                        Text(s.why)
                            .font(.system(.body, design: .serif))
                            .lineSpacing(3)
                    }
                }

                if !s.changes.isEmpty {
                    block("What’s coming") {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(s.changes.enumerated()), id: \.offset) { _, c in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Image(systemName: "arrow.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        if !c.when.isEmpty {
                                            Text(c.when)
                                                .font(.system(.subheadline, design: .serif).weight(.semibold))
                                        }
                                        Text(c.what)
                                            .font(.system(.body, design: .serif))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                }

                if let h = s.heads {
                    Label {
                        Text(h).font(.system(.body, design: .serif))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.orange.opacity(0.14), in: .rect(cornerRadius: 14))
                }

                Text(s.byModel
                     ? "Retold on your iPhone by Apple Intelligence from the forecasters’ notes below. Their words are the final say."
                     : "Apple Intelligence isn’t on, so this is the forecasters’ own summary with the shorthand spelled out.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .animation(.easeOut(duration: 0.25), value: s)
        } else {
            waiting(writing ? "Putting it in plain words…" : "Reading the forecasters’ notes…")
        }
    }

    private func raw(_ d: ForecastDiscussion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().padding(.vertical, 6)
            Button {
                withAnimation(.snappy) { showRaw.toggle() }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("In the forecasters’ words")
                            .font(.system(.headline, design: .serif))
                        Text("National Weather Service \(d.officeName) · \(issued(d.issued))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(showRaw ? 0 : -90))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showRaw {
                Text(Self.reflowed(d.rawText))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.85))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Link(destination: d.webURL) {
                Label("Open on weather.gov", systemImage: "arrow.up.right")
                    .font(.footnote.weight(.medium))
            }
            .padding(.top, 4)
        }
    }

    /// The forecasters' text word for word, but with their 66-column hard wraps joined so it
    /// flows at phone width. Short lines (headings, codes, lists) keep their breaks.
    static func reflowed(_ text: String) -> String {
        var out = ""
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { out += "\n\n"; continue }
            if out.hasSuffix(" ") { out += t } else {
                if !out.isEmpty && !out.hasSuffix("\n") { out += "\n" }
                out += t
            }
            // A long line ending mid-sentence was wrapped by the 66-column format: join the next.
            if line.count >= 55 { out += " " }
        }
        return out.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func block<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(text).font(.system(.body, design: .serif).italic()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(.body, design: .serif)).foregroundStyle(.secondary)
    }

    private func issued(_ date: Date) -> String {
        let mins = Int(-date.timeIntervalSinceNow / 60)
        let ago = mins < 60 ? "\(max(mins, 1)) min ago" : "\(mins / 60) hr ago"
        return "written \(ago)"
    }

    // MARK: Loading

    private func load() async {
        do {
            let d = try await WhyCache.discussion(latitude: latitude, longitude: longitude)
            phase = .ready(d)
            if let cached = WhyCache.stories[d.id] { story = cached; return }
            writing = true
            let s = await DiscussionExplainer.explain(d, place: place, feelsNow: feelsNow) { partial in
                story = partial
            }
            story = s
            writing = false
            WhyCache.stories[d.id] = s
        } catch DiscussionService.Failure.notCovered {
            phase = .notCovered
        } catch {
            print("Why card:", error)
            phase = .failed
        }
    }
}

/// Discussions come out a few times a day; keep the latest per spot for half an hour,
/// and each retelling for as long as its discussion is current.
@MainActor
enum WhyCache {
    static var stories: [String: WhyStory] = [:]
    private static var discussions: [String: (ForecastDiscussion, Date)] = [:]

    static func discussion(latitude: Double, longitude: Double) async throws -> ForecastDiscussion {
        let key = String(format: "%.2f,%.2f", latitude, longitude)
        if let (d, fetched) = discussions[key], Date().timeIntervalSince(fetched) < 30 * 60 { return d }
        let d = try await DiscussionService.latest(latitude: latitude, longitude: longitude)
        discussions[key] = (d, Date())
        return d
    }
}
