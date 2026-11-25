import SwiftUI

struct ContentView: View {
    @State private var model = AppModel()
    @State private var showHelp = false
    @State private var showMoon = false
    @State private var showSeaFull = false
    @State private var showPlaces = false
    @State private var showWhy = false
    @State private var showRain = false
    @Environment(\.scenePhase) private var scenePhase
    /// Filming only; shows everything at once unless a debug build asks for the type-on reveal.
    private var reveal: DemoReveal { .shared }

    var body: some View {
        ZStack {
            GlassBackdrop(target: look, scene: scene)

            // Soft shade behind the top text so it reads over bright skies.
            VStack {
                LinearGradient(colors: [.black.opacity(0.38), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 220)
                Spacer()
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            if let f = model.forecast, let h = model.selectedHour, let felt = model.selectedFelt {
                overlay(forecast: f, hour: h, felt: felt)
            } else if !reveal.active {
                ProgressView().tint(.white)
            }
        }
        .sheet(isPresented: $showPlaces) {
            PlacePicker(choice: model.placeChoice) { model.choose($0) }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.thickMaterial)
        }
        .sheet(isPresented: $showWhy) {
            if let f = model.forecast {
                WhyCard(place: f.place, latitude: f.latitude, longitude: f.longitude,
                        feelsNow: model.felt.first.map { f in
                            [f.headline.lowercased(), f.meaning].compactMap { $0 }.joined(separator: ", ")
                        })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.thickMaterial)
            }
        }
        .sheet(isPresented: $showRain) {
            RainSheet(model: model)
                .presentationDetents([.height(490), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.thickMaterial)
        }
        #if DEBUG
        .task {
            // Filming and tuning: `-openMoon YES` goes straight to the moon sheet once the forecast is in.
            guard UserDefaults.standard.bool(forKey: "openMoon") || UserDefaults.standard.bool(forKey: "seaFull") else { return }
            while model.forecast == nil { try? await Task.sleep(for: .milliseconds(300)) }
            if UserDefaults.standard.bool(forKey: "seaFull") { showSeaFull = true } else { showMoon = true }
        }
        .fullScreenCover(isPresented: $showSeaFull) {
            if let f = model.forecast { SeaFullFilm(latitude: f.latitude, longitude: f.longitude) }
        }
        #endif
        .sheet(isPresented: $showMoon) {
            if let f = model.forecast {
                MoonSheet(place: f.place, latitude: f.latitude, longitude: f.longitude, timeZone: f.timeZone)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(.black)
            }
        }
        .sheet(isPresented: $showHelp) {
            HowFeelWorksView(attribution: model.attribution)
                .presentationDragIndicator(.visible)
                .presentationBackground(.thickMaterial)
        }
        .task {
            await model.load()
            reveal.begin()
            async let wiped: Void = reveal.playWipe(in: UIScreen.main.bounds.size)
            async let asked: Void = reveal.playWhy { showWhy = true }
            async let turned: Void = reveal.playFlip()
            await reveal.playDial { model.selectedIndex = $0 }
            await wiped
            await asked
            await turned
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await model.refreshIfStale()
                    await model.refreshMinutes()     // the next hour changes faster than the day
                    await model.syncReminder()       // iOS may have rung it while we were away
                    await model.keepLiveCurrent()    // and the lock-screen card may have gone out of date
                }
                // The lock-screen card is brought up to date (or taken away) when the minutes load.
            }
        }
    }

    private var look: WeatherLook {
        guard let f = model.forecast, let h = model.selectedHour else { return WeatherLook() }
        return .from(h, latitude: f.latitude, longitude: f.longitude)
    }

    private var scene: (name: String, image: UIImage)? {
        guard let f = model.forecast, let h = model.selectedHour else { return nil }
        return SceneLibrary.scene(for: h, latitude: f.latitude, longitude: f.longitude, timeZone: f.timeZone)
    }

    @ViewBuilder
    private func overlay(forecast f: Forecast, hour h: HourSample, felt: FeltWeather) -> some View {
        let cue = reveal.cues(for: felt)      // filming only; unused otherwise
        VStack(alignment: .leading, spacing: 0) {
            // Where, and help
            HStack(alignment: .center, spacing: 8) {
                // Tap the place to switch to another painted city.
                Button { showPlaces = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: f.isCurrentLocation ? "location.fill" : "mappin.and.ellipse")
                        Text(f.place)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .opacity(0.7)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(f.place). Change place")
                Spacer()
                if f.isSample {
                    Text("Sample data")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .glassEffect(.regular, in: .capsule)
                }
                // Back to here and now. Only there once you've picked another place or turned the dial.
                if model.isAwayFromHereAndNow {
                    Button {
                        withAnimation(.snappy(duration: 0.3)) { model.returnToHereAndNow() }
                    } label: {
                        Image(systemName: "location.fill")
                            .font(.footnote.weight(.semibold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityLabel("Back to here and now")
                    .accessibilityHint("Shows your current location at the current time")
                }
                // The moon tonight, and the tides it pulls. Wears today's phase.
                Button { showMoon = true } label: {
                    Image(systemName: moonSymbol(f))
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("The moon and tides")
                // Why is it like this? The forecasters' notes, in plain words.
                Button { showWhy = true } label: {
                    Text("Why")
                        .font(.system(.subheadline, design: .serif).weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                // Filming only: a fingertip-sized touch lands on the button and it gives a little.
                .overlay {
                    Circle()
                        .fill(.white.opacity(reveal.whyPressed ? 0.42 : 0))
                        .frame(width: 58, height: 58)
                        .scaleEffect(reveal.whyPressed ? 1 : 0.5)
                        .blur(radius: 1.5)
                        .allowsHitTesting(false)
                }
                .scaleEffect(reveal.whyPressed ? 0.93 : 1)
                .accessibilityLabel("Why the weather is like this")
                Button { showHelp = true } label: {
                    Image(systemName: "questionmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("How Kairos works")
            }
            .fadeIn(at: cue.frame, over: 0.8)   // the frame comes last, with the dial
            .animation(.snappy(duration: 0.3), value: model.isAwayFromHereAndNow)
            .sensoryFeedback(.impact(weight: .light), trigger: model.isAwayFromHereAndNow) { was, now in was && !now }

            // At a glance: how warm it feels, and the shape of the day
            // A diagonal stagger: the number top-left, the dial tucked in below it on the right,
            // the words bottom-left. Each owns a corner of the painting.
            VStack(spacing: 0) {
                HStack {
                    if let r = model.selectedReading {
                        temperatureToggle(feelF: r.feelC.fahrenheit)
                    }
                    Spacer(minLength: 0)
                }
                HStack {
                    Spacer(minLength: 0)
                    DayDial(hours: f.hours, latitude: f.latitude, longitude: f.longitude, timeZone: f.timeZone,
                            selected: $model.selectedIndex, size: 222)
                        .fadeIn(at: cue.frame, over: 0.8)   // last: the next shot plays with it
                }
                .padding(.top, -78)
                .padding(.trailing, -10)
            }
            .padding(.top, 2)

            Spacer(minLength: 4)

            // How it feels
            FeltPanel(felt: felt)
                .padding(.bottom, 10)

            // What the rain is doing, only while there's rain in the next hour. Checked every
            // minute, so the strip leaves on its own once the rain has passed.
            TimelineView(.everyMinute) { _ in
                if model.showsRain, let rain = model.minuteRain {
                    RainStrip(rain: rain, reminder: model.reminder, metric: model.units == .metric) { showRain = true }
                        .padding(.bottom, 8)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            if let a = model.attribution {
                WeatherAttributionView(attribution: a)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .fadeIn(at: cue.frame, over: 0.8)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 14, y: 2)
        // No animation on the selected hour here: the number and the words switch at once, so
        // turning through several hours never leaves half-faded text. The dial glides on its own.
    }

    /// The moon's phase right now, as one of the system's eight moon symbols.
    private func moonSymbol(_ f: Forecast) -> String {
        let m = MoonMath.moment(at: Date(), latitude: f.latitude, longitude: f.longitude)
        let names = ["New Moon": "new.moon", "Waxing Crescent": "waxing.crescent", "First Quarter": "first.quarter",
                     "Waxing Gibbous": "waxing.gibbous", "Full Moon": "full.moon", "Waning Gibbous": "waning.gibbous",
                     "Last Quarter": "last.quarter", "Waning Crescent": "waning.crescent"]
        return "moonphase." + (names[m.phaseName] ?? "full.moon")
    }

    /// The one number on screen, kept faint so it never competes with the words.
    /// Tap to switch °F / °C (which also switches wind and rain units in the facts).
    private func temperatureToggle(feelF: Double) -> some View {
        let u = model.units
        return Button { model.toggleUnits() } label: {
            VStack(alignment: .leading, spacing: -16) {
                HStack(alignment: .top, spacing: 2) {
                    // Headline-sized: it looms over the dial the way the words anchor the bottom.
                    Text("\(u.degrees(feelF))°")
                        .font(.system(size: 132, weight: .light, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)   // room for 100°+ and below-zero readings
                        .contentTransition(.numericText(value: Double(u.degrees(feelF))))
                        .rollIn(at: 0.0, over: 0.9)
                    // Unit sits up by the degree sign, clear of the dial below.
                    Text(u.symbol)
                        .font(.system(.title2, design: .serif))
                        .opacity(0.7)
                        .fadeIn(at: 0.6, over: 0.5)
                        .padding(.top, 30)
                }
                // Always the feels-like temperature, never the thermometer.
                Text("feels")
                    .font(.system(.title3, design: .serif).italic())
                    .opacity(0.8)
                    .rollIn(at: 0.7, over: 0.5)
                    .padding(.leading, 8)
            }
            .foregroundStyle(.white.opacity(0.92))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.3), value: u)
        .sensoryFeedback(.selection, trigger: u)
        .accessibilityLabel("Feels \(u.degrees(feelF)) degrees \(u == .imperial ? "Fahrenheit" : "Celsius")")
        .accessibilityHint("Switches to \(u == .imperial ? "Celsius" : "Fahrenheit")")
    }

}

#Preview {
    ContentView()
}
