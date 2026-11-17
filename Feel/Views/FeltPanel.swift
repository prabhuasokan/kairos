import SwiftUI

/// The heart of the screen: how it feels in words, with the card of facts always beneath.
struct FeltPanel: View {
    let felt: FeltWeather

    var body: some View {
        let cue = DemoReveal.shared.cues(for: felt)      // filming only; unused otherwise
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text(felt.headline)
                    .font(.system(size: headlineSize, weight: .regular, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .lineSpacing(-4)
                    .contentTransition(.opacity)
                    .fixedSize(horizontal: false, vertical: true)
                    .rollIn(at: cue.headline, over: 1.0)

                // What the word means, for anyone who's never heard "raw" used about weather.
                if let meaning = felt.meaning {
                    Text(meaning)
                        .font(.system(.title3, design: .serif).italic())
                        .foregroundStyle(.white.opacity(0.82))
                        .contentTransition(.opacity)
                        .padding(.top, -4)
                        .rollIn(at: cue.meaning, over: 0.7)
                }

                // What's coming.
                if let trend = felt.trend {
                    Label {
                        Text(trend.capitalizedFirst)
                    } icon: {
                        Image(systemName: "arrow.right")
                            .font(.footnote.weight(.semibold))

                    }
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(.white.opacity(0.9))
                    .contentTransition(.opacity)
                    .rollIn(at: cue.trend, over: 0.9)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel([felt.headline, felt.meaning, felt.trend].compactMap { $0 }.joined(separator: ". "))

            // Always there: the plain-talk front, the numbers one tap away.
            FactsCard(facts: felt.facts, linesAt: cue.lines)
                .padding(.top, 6)
                .fadeIn(at: cue.card, over: 0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One word stands tall; a phrase steps down so it fits in two lines.
    private var headlineSize: CGFloat {
        switch felt.headline.split(separator: " ").count {
        case 1: 80
        case 2, 3: 54
        default: 46
        }
    }
}

/// Every fact behind the words, on a card with two faces:
/// the front says it the way people talk, the back shows the numbers.
/// Same rows, same icons, same order on both sides. Tap to flip; the side you prefer is remembered.
struct FactsCard: View {
    let facts: [FeltFact]
    /// Filming only: when the first line rolls in.
    var linesAt = 5.0
    @AppStorage("factsCardShowsNumbers") private var prefersNumbers = false

    var body: some View {
        // Filming only: `flipped` shows the other side for a moment. Otherwise always false.
        let showsNumbers = prefersNumbers != DemoReveal.shared.flipped
        ZStack {
            face(numbers: false)
                .opacity(showsNumbers ? 0 : 1)
            face(numbers: true)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(showsNumbers ? 1 : 0)
        }
        .rotation3DEffect(.degrees(showsNumbers ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82)) { prefersNumbers.toggle() }
        }
        .sensoryFeedback(.selection, trigger: showsNumbers)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(facts.map { showsNumbers ? $0.text : $0.plain }.joined(separator: ". "))
        .accessibilityHint(showsNumbers ? "Shows it in plain words" : "Shows the numbers")
        .accessibilityAddTraits(.isButton)
    }

    private func face(numbers: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(numbers ? "The numbers" : "What it's like out")
                Spacer()
                Label(numbers ? "In words" : "Numbers", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                    .labelStyle(.titleAndIcon)
            }
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(.white.opacity(0.55))
            .padding(.bottom, 2)

            ForEach(Array(facts.enumerated()), id: \.element) { i, fact in
                // Filming only: each line rolls in in turn. Otherwise all are simply there.
                let at = linesAt + Double(i) * 0.26
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: fact.symbol.isEmpty ? "circle" : fact.symbol)
                        .font(.subheadline)
                        .frame(width: 22)
                        .foregroundStyle(.white.opacity(0.7))
                    if numbers {
                        Text(fact.text).font(.subheadline)
                    } else {
                        Text(fact.plain)
                            .font(.system(.callout, design: .serif))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .rollIn(at: at, over: 0.7)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
