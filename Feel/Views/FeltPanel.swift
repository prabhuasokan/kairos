import SwiftUI

/// The heart of the screen: how it feels, in words, with the facts behind them.
/// Tap to reveal every fact; tap again to hide.
struct FeltPanel: View {
    let felt: FeltWeather
    @Binding var showFacts: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(felt.headline)
                .font(.system(size: headlineSize, weight: .regular, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .lineSpacing(-4)
                .contentTransition(.opacity)
                .fixedSize(horizontal: false, vertical: true)

            // What the word means, for anyone who's never heard "raw" used about weather.
            if let meaning = felt.meaning {
                Text(meaning)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(.white.opacity(0.82))
                    .contentTransition(.opacity)
                    .padding(.top, -4)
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
                .padding(.top, 2)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(felt.evidence.map(\.short).joined(separator: "  ·  "))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
                    .contentTransition(.opacity)
                Image(systemName: showFacts ? "chevron.up" : "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(.top, 4)

            if showFacts {
                FactsCard(facts: felt.facts)
                    .padding(.top, 8)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy(duration: 0.3)) { showFacts.toggle() } }
        .animation(.easeInOut(duration: 0.35), value: felt)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(showFacts ? "Hides the details" : "Shows all the details")
        .accessibilityAddTraits(.isButton)
    }

    /// One word stands tall; a phrase steps down so it fits in two lines.
    private var headlineSize: CGFloat {
        switch felt.headline.split(separator: " ").count {
        case 1: 88
        case 2, 3: 60
        default: 50
        }
    }

    private var accessibilityText: String {
        ([felt.headline, felt.meaning, felt.trend].compactMap { $0 } + felt.evidence.map(\.short)).joined(separator: ". ")
    }
}

/// Every fact behind the words, on a card with two faces:
/// the front says it the way people talk, the back shows the numbers.
/// Same rows, same icons, same order on both sides. Tap to flip; the side you prefer is remembered.
struct FactsCard: View {
    let facts: [FeltFact]
    @AppStorage("factsCardShowsNumbers") private var showsNumbers = false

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
        VStack(alignment: .leading, spacing: 11) {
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

            ForEach(facts, id: \.self) { fact in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: fact.symbol.isEmpty ? "circle" : fact.symbol)
                        .font(.subheadline)
                        .frame(width: 22)
                        .foregroundStyle(.white.opacity(0.7))
                    if numbers {
                        Text(fact.text).font(.subheadline)
                    } else {
                        Text(fact.plain)
                            .font(.system(.body, design: .serif))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
