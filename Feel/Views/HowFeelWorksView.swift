import SwiftUI
import WeatherKit

/// The explainer behind the ? button. Every word and scale here is read from FeltLexicon,
/// so this page always matches what the app actually says.
struct HowFeelWorksView: View {
    /// Present when the forecast is live from Apple Weather.
    var attribution: WeatherAttribution? = nil
    @Environment(\.dismiss) private var dismiss
    /// The sections that are open. All start folded.
    @State private var open: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    intro
                    // A table of contents: every part folded to its title and one line until opened.
                    VStack(alignment: .leading, spacing: 0) {
                        section("Six things you feel", note: "Warmth, air moisture, wind, sky, wet and sun strength.") {
                            VStack(spacing: 14) { ForEach(Self.dimensions) { DimensionCard(d: $0) } }
                        }
                        section("Words that carry more", note: "When several things combine into one familiar feeling, Kairos uses the word people already say.") {
                            compounds
                        }
                        section("How hard is it raining?",
                                note: "Rain is measured in millimetres an hour: how deep it would stand on flat ground if none of it drained away.") {
                            rainScale
                        }
                        section("The moon and the sea", note: "A real moon, lit by the real sun. And when the ocean is worth the trip.") {
                            moonAndSea
                        }
                        section("How the words are chosen", note: "Four steps, every hour.") { steps }
                        Divider().overlay(.white.opacity(0.12))
                    }
                    numbersNote
                    sources
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 48)
            }
            .scrollIndicators(.hidden)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: Intro

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How Kairos works")
                .font(.system(size: 40, weight: .regular, design: .serif))
            Text("A thermometer measures the air. Your body feels more than that: sun on your skin, wind pulling heat away, damp air that won't let you warm up or sweat dry.")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(.primary.opacity(0.9))
            Text("Every hour, Kairos reads six of these and tells you, in plain words, the ones that matter right now.")
                .font(.system(.body, design: .serif))
                .foregroundStyle(.secondary)
            nameNote.padding(.top, 10)
        }
    }

    /// Why it's called Kairos.
    private var nameNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Kairos").font(.system(.title3, design: .serif))
                Text("καιρός").font(.system(.title3, design: .serif).italic()).foregroundStyle(.secondary)
            }
            Text("In ancient Greek, kairos is the right moment: time as you live it, not time on a clock. In Greek today, it is simply the word for weather.")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle().fill(.white.opacity(0.25)).frame(width: 2)
        }
    }

    // MARK: Dimensions

    struct Dimension: Identifiable {
        let id: String
        let icon: String
        let what: String
        let words: [String]
        let colors: [Color]?
        let grounded: String
    }

    static let dimensions: [Dimension] = [
        Dimension(id: "Warmth", icon: "thermometer.medium",
                  what: "What the temperature feels like on you: the air, plus sun on your skin, minus the heat wind carries away.",
                  words: FeltLexicon.warmthBands.map(\.word), colors: warmthColors,
                  grounded: "Steadman's apparent temperature, with the National Weather Service wind-chill formula in the cold."),
        Dimension(id: "Air moisture", icon: "humidity",
                  what: "How heavy the air feels. Dew point, not humidity %, is what you notice: past 65° your sweat stops cooling you.",
                  words: FeltLexicon.moistureScale, colors: nil,
                  grounded: "The dew-point comfort scale meteorologists use."),
        Dimension(id: "Wind", icon: "wind",
                  what: "How much the air is moving and how sharply it gusts. In the cold, wind counts for more.",
                  words: FeltLexicon.windLevels.map(\.word.word) + ["gusty"], colors: nil,
                  grounded: "The Beaufort wind scale, plus gust strength."),
        Dimension(id: "Sky", icon: "cloud.sun",
                  what: "How bright or grey it is outside, and whether fog is closing in.",
                  words: FeltLexicon.skyScale, colors: nil,
                  grounded: "Cloud cover and reported conditions."),
        Dimension(id: "Wet", icon: "umbrella",
                  what: "Anything falling from the sky, and how hard.",
                  words: FeltLexicon.wetScale, colors: nil,
                  grounded: "Precipitation type and intensity, hour by hour."),
        Dimension(id: "Sun strength", icon: "sun.max",
                  what: "How hard the sun hits when it's already warm: the kind that burns.",
                  words: FeltLexicon.sunScale, colors: nil,
                  grounded: "Sunlight reaching the ground, from the sun's angle and the clouds, and the UV index."),
    ]

    /// frigid … scorching
    static let warmthColors: [Color] = [
        Color(red: 0.17, green: 0.23, blue: 0.55), Color(red: 0.21, green: 0.34, blue: 0.72),
        Color(red: 0.29, green: 0.50, blue: 0.82), Color(red: 0.42, green: 0.64, blue: 0.87),
        Color(red: 0.58, green: 0.76, blue: 0.89), Color(red: 0.55, green: 0.74, blue: 0.70),
        Color(red: 0.62, green: 0.70, blue: 0.40), Color(red: 0.86, green: 0.70, blue: 0.32),
        Color(red: 0.92, green: 0.56, blue: 0.24), Color(red: 0.88, green: 0.41, blue: 0.20),
        Color(red: 0.76, green: 0.24, blue: 0.17),
    ]

    // MARK: Compounds

    private var compounds: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(FeltLexicon.compounds, id: \.word) { c in
                VStack(alignment: .leading, spacing: 6) {
                    Text(c.word.capitalizedFirst)
                        .font(.system(.title2, design: .serif))
                    Text(c.meaning)
                        .font(.system(.subheadline, design: .serif).italic())
                        .foregroundStyle(.primary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text(c.recipe.joined(separator: " + "))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
                .background(.white.opacity(0.06), in: .rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.08)))
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Rain

    private struct RainStep: Identifiable {
        let id: String
        let range: String
        let level: Int
        let feel: String
    }

    private static let rainSteps: [RainStep] = [
        RainStep(id: "Mist", range: "under 0.5 mm/hr  ·  0.02 in/hr", level: 1,
                 feel: "Fine enough to hang in the air. Your glasses fog before your coat gets wet."),
        RainStep(id: "Drizzle", range: "0.5 to 2.5 mm/hr  ·  up to 0.1 in/hr", level: 2,
                 feel: "You feel it on your face. A short walk leaves you speckled, not soaked."),
        RainStep(id: "Rain", range: "2.5 to 7.6 mm/hr  ·  up to 0.3 in/hr", level: 3,
                 feel: "Proper rain. Puddles gather and you want an umbrella."),
        RainStep(id: "Pouring", range: "over 7.6 mm/hr  ·  0.3 in/hr", level: 4,
                 feel: "It bounces off the pavement. Without cover you're soaked in minutes."),
    ]

    private var rainScale: some View {
        VStack(alignment: .leading, spacing: 14) {
            // One picture for the number itself.
            VStack(alignment: .leading, spacing: 6) {
                Text("1 mm an hour")
                    .font(.system(.title3, design: .serif))
                Text("A layer of water as thin as a credit card, built up over an hour. On a square metre of patio that's a full litre: one big bottle of water.")
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(.primary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.08)))

            ForEach(Self.rainSteps) { r in
                HStack(alignment: .top, spacing: 12) {
                    Capsule()
                        .fill(RainPalette.bright[r.level])
                        .frame(width: 4, height: 44)
                        .padding(.top, 3)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(r.id).font(.system(.title3, design: .serif))
                            Spacer(minLength: 8)
                            Text(r.range)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        Text(r.feel)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }

            Text("When you open the next hour, its dashed lines sit at these same steps, so a bar above the 7.6 line is pouring.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: The moon and the sea

    private struct SeaStep: Identifiable {
        let id: String
        let example: String
        let level: Int
        let feel: String
    }

    private static let seaSteps: [SeaStep] = [
        SeaStep(id: "Still", example: "1 ft every 8 s", level: 0,
                feel: "Barely moving. A lake with a tide."),
        SeaStep(id: "Lapping", example: "2 ft every 9 s", level: 1,
                feel: "Small, tidy waves folding onto the sand."),
        SeaStep(id: "Rolling", example: "4 ft every 13 s", level: 2,
                feel: "Steady lines of swell. An ordinary good day on an open coast."),
        SeaStep(id: "Dancing", example: "7 ft every 14 s", level: 3,
                feel: "Spray off the rocks, and a boom you hear before you see the water."),
        SeaStep(id: "Thundering", example: "13 ft every 18 s", level: 4,
                feel: "The whole shore shakes. Rare, and best watched from well back."),
    ]

    private var moonAndSea: some View {
        VStack(alignment: .leading, spacing: 14) {
            card("The moon is the real one",
                 "It is not a drawing. It is NASA's map of the actual surface, photographed from orbit, wrapped around a sphere and lit from wherever the sun truly is at that minute. It tilts the way it hangs in your own sky, so a crescent lies on its back near the equator and stands upright further north.")
            card("Why the craters have depth",
                 "The same spacecraft measured the height of the ground with a laser, billions of times. Kairos uses those heights, so crater walls and mountains catch the light or fall dark. Look along the line between day and night, where the sun sits low. A full moon looks flat because the sun is right behind you. The real one does too. The slopes are leaned to twice their true steepness so they read at the size of a phone.")

            Text("Reading the waves")
                .font(.system(.title3, design: .serif))
                .padding(.top, 10)
            card("13 ft waves every 18 s",
                 "Two numbers describe the sea. The first is height: how tall the bigger waves stand, trough to crest, out past the breakers. The second is the gap: the seconds between one crest and the next.\n\nThe gap matters more than it sounds. Waves a few seconds apart are local chop, raised by today's wind. Waves fifteen or more seconds apart were born in a storm far away, sometimes a hurricane a thousand miles off, and each one moves a great deal more water. Six feet every 7 seconds is a bumpy day. Six feet every 17 seconds shakes the beach.")
            ForEach(Self.seaSteps) { r in
                HStack(alignment: .top, spacing: 12) {
                    Capsule()
                        .fill(Color.cyan.opacity(0.25 + 0.18 * Double(r.level)))
                        .frame(width: 4, height: 44)
                        .padding(.top, 3)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(r.id).font(.system(.title3, design: .serif))
                            Spacer(minLength: 8)
                            Text(r.example)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(r.feel)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text("The word comes from height times height times gap. Double the height and it counts four times over; a longer gap lifts it again. For right now the numbers are measured by the nearest ocean buoy. For the week ahead they are the Weather Service's forecast. Both describe the open water: at the shore, waves rear up and break taller.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("Reading the tide")
                .font(.system(.title3, design: .serif))
                .padding(.top, 10)
            card("Why the water rises",
                 "The moon pulls the ocean into a bulge, and the Earth turns beneath it. Most coasts get two high tides and two lows a day. Heights are in feet above the average of each day's lowest low.")
            card("King tide",
                 "At full moon and new moon, the sun and moon pull in a line and the highs run higher. A few times a year the moon is also at its closest to us, and the highs run higher still. Kairos looks at a full year of tides for your nearest station, about 700 high tides, and calls the twenty highest king tides.")
            card("Above the tide table",
                 "The tide table knows only the moon and the sun. Storms, low pressure and onshore wind pile extra water against the coast. Kairos compares the live water gauge with the table and tells you the difference. That gap is what a storm is adding.")
            card("Best moment",
                 "When the waves are Rolling or bigger, the show is best near the day's highest tide in daylight: the water reaches furthest up the shore just as the swell arrives. A king tide under a Thundering swell is the ocean at its most dramatic.")

            Text("The sea shows for United States coasts for now, within about 50 miles of a tide station. Official warnings are there too, folded away at the bottom of the card.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.title3, design: .serif))
            Text(body)
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }

    // MARK: Steps

    private var steps: some View {
        VStack(alignment: .leading, spacing: 18) {
            step(1, "Measure", "Each hour of the forecast becomes what your body notices: how warm it feels, dew point, wind and gusts, cloud, rain and sun.")
            step(2, "Score", "Each of the six gets a word, and a score for how far it is from an ordinary, comfortable hour.")
            step(3, "Choose", "If one familiar word captures several at once, like raw, brisk or balmy, Kairos uses it. Otherwise it pairs the two that stand out most: grey and chilly.")
            step(4, "Look ahead", "It watches the next six hours for a change worth knowing about: rain starting, wind easing, the fog lifting.")
            example.padding(.top, 6)
        }
    }

    private func step(_ n: Int, _ title: String, _ body: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)")
                .font(.system(.subheadline, design: .serif).weight(.semibold))
                .frame(width: 28, height: 28)
                .background(.white.opacity(0.1), in: .circle)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(body).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What the main screen shows for a real November morning in Manhattan.
    private var example: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("A real November morning in Manhattan")
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .textCase(.uppercase).tracking(0.6)
            Text("Raw and drizzly")
                .font(.system(size: 38, design: .serif))
                .padding(.top, 4)
            Text("cold, damp and windy")
                .font(.system(.body, design: .serif).italic())
                .foregroundStyle(.primary.opacity(0.82))
            Label("Drying out by 12 pm", systemImage: "arrow.right")
                .font(.system(.subheadline, design: .serif))
                .padding(.top, 2)
            Text("Humidity 67%  ·  Gusts 26 mph  ·  Light drizzle")
                .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                .padding(.top, 4)
            Text("The thermometer said 45°, but it felt like 41°. The gusts and the drizzle are why it felt raw, and why it says so.")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.top, 8)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.1)))
    }

    // MARK: Footer

    private var numbersNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("The numbers are always there", systemImage: "hand.tap")
                .font(.headline)
            Text("Tap the words on the main screen to see every fact behind them: feels-like and thermometer temperature, wind and its direction, dew point and humidity, cloud cover, rain and UV.")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Built on")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .textCase(.uppercase).tracking(0.6)
            Text("Steadman's apparent temperature  ·  NWS wind chill  ·  the dew-point comfort scale  ·  the Beaufort wind scale  ·  the Kasten–Czeplak cloud model for sunlight  ·  forecasts from Apple Weather  ·  the moon's surface and heights from NASA's Lunar Reconnaissance Orbiter  ·  tides, water gauges and buoys from NOAA  ·  wave forecasts from the National Weather Service")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let attribution {
                WeatherAttributionView(attribution: attribution, height: 14)
                    .padding(.top, 6)
            }
        }
    }

    // MARK: Helpers

    /// A section that folds to its title and one line. Tap to open.
    private func section<Content: View>(_ title: String, note: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        let isOpen = open.contains(title)
        return VStack(alignment: .leading, spacing: 0) {
            Divider().overlay(.white.opacity(0.12))
            Button {
                withAnimation(.snappy(duration: 0.3)) {
                    if isOpen { open.remove(title) } else { open.insert(title) }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title).font(.system(.title2, design: .serif))
                        Text(note).font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.vertical, 18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Folds this section" : "Opens this section")
            if isOpen {
                content()
                    .padding(.bottom, 26)
                    .transition(.opacity)
            }
        }
    }
}

private struct DimensionCard: View {
    let d: HowFeelWorksView.Dimension

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(d.id, systemImage: d.icon)
                .font(.system(.title3, design: .serif))
            Text(d.what)
                .font(.subheadline).foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)

            WrapLayout(spacing: 6) {
                ForEach(Array(d.words.enumerated()), id: \.offset) { i, w in
                    Text(w)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(chip(i), in: .capsule)
                        .foregroundStyle(d.colors != nil ? .white : .primary)
                }
            }

            Text(d.grounded)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }

    /// Warmth gets its temperature colors; other scales deepen from mild to extreme.
    private func chip(_ i: Int) -> Color {
        if let colors = d.colors { return colors[min(i, colors.count - 1)] }
        let t = Double(i) / Double(max(1, d.words.count - 1))
        return .white.opacity(0.08 + 0.22 * t)
    }
}

/// Lays children out left to right, wrapping onto new lines like words in a sentence.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var r = rows[rows.count - 1]
            r.width = r.indices.isEmpty ? size.width : r.width + spacing + size.width
            r.height = max(r.height, size.height)
            r.indices.append(i)
            rows[rows.count - 1] = r
        }
        return rows
    }
}

#Preview {
    HowFeelWorksView().preferredColorScheme(.dark)
}
