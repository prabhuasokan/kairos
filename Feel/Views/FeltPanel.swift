import SwiftUI

/// The heart of the screen: how it feels in words, with the card of facts always beneath.
struct FeltPanel: View {
    let felt: FeltWeather
    private var reveal: DemoReveal { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                reveal.text(felt.headline, at: 1.3, perSecond: 20)
                    .font(.system(size: headlineSize, weight: .regular, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .lineSpacing(-4)
                    .contentTransition(.opacity)
                    .fixedSize(horizontal: false, vertical: true)

                // What the word means, for anyone who's never heard "raw" used about weather.
                if let meaning = felt.meaning {
                    reveal.text(meaning, at: 2.0, perSecond: 34)
                        .font(.system(.title3, design: .serif).italic())
                        .foregroundStyle(.white.opacity(0.82))
                        .contentTransition(.opacity)
                        .padding(.top, -4)
                }

                // What's coming.
                if let trend = felt.trend {
                    Label {
                        reveal.text(trend.capitalizedFirst, at: 2.2, perSecond: 30)
                    } icon: {
                        Image(systemName: "arrow.right")
                            .font(.footnote.weight(.semibold))
                            .opacity(reveal.opacity(at: 2.1, over: 0.2))
                    }
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(.white.opacity(0.9))
                    .contentTransition(.opacity)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel([felt.headline, felt.meaning, felt.trend].compactMap { $0 }.joined(separator: ". "))

            // Always there: the plain-talk front, the numbers one tap away.
            FactsCard(facts: felt.facts)
                .padding(.top, 6)
                .opacity(reveal.opacity(at: 2.8, over: 0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.35), value: felt)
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
    @AppStorage("factsCardShowsNumbers") private var showsNumbers = false
    private var reveal: DemoReveal { .shared }

    var body: some View {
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
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82)) { showsNumbers.toggle() }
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
                // Filming only: each line types itself in turn. Otherwise all are simply there.
                let at = 3.1 + Double(i) * 0.28
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: fact.symbol.isEmpty ? "circle" : fact.symbol)
                        .font(.subheadline)
                        .frame(width: 22)
                        .foregroundStyle(.white.opacity(0.7))
                        .opacity(reveal.opacity(at: at - 0.1, over: 0.2))
                    if numbers {
                        Text(fact.text).font(.subheadline)
                    } else {
                        reveal.text(fact.plain, at: at, perSecond: 55)
                            .font(.system(.callout, design: .serif))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
