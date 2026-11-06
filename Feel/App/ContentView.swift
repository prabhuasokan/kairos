import SwiftUI

struct ContentView: View {
    @State private var model = AppModel()
    @State private var showFacts = false
    @State private var showHelp = false
    @Environment(\.scenePhase) private var scenePhase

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
            } else {
                ProgressView().tint(.white)
            }
        }
        .sheet(isPresented: $showHelp) {
            HowFeelWorksView(attribution: model.attribution)
                .presentationDragIndicator(.visible)
                .presentationBackground(.thickMaterial)
        }
        .task { await model.load() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshIfStale() } }
        }
    }

    private var look: WeatherLook {
        guard let f = model.forecast, let h = model.selectedHour else { return WeatherLook() }
        return .from(h, latitude: f.latitude, longitude: f.longitude)
    }

    private var scene: (name: String, image: UIImage)? {
        guard let f = model.forecast, let h = model.selectedHour else { return nil }
        return SceneLibrary.scene(for: h, latitude: f.latitude, longitude: f.longitude)
    }

    @ViewBuilder
    private func overlay(forecast f: Forecast, hour h: HourSample, felt: FeltWeather) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Where, and help
            HStack(alignment: .center, spacing: 8) {
                Label(f.place, systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                Spacer()
                if f.isSample {
                    Text("Sample data")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .glassEffect(.regular, in: .capsule)
                }
                Button { showHelp = true } label: {
                    Image(systemName: "questionmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("How Kairos works")
            }

            // At a glance: how warm it feels, and the shape of the day
            HStack(alignment: .center, spacing: 8) {
                if let r = model.selectedReading {
                    temperatureToggle(feelF: r.feelC.fahrenheit)
                }
                Spacer(minLength: 0)
                DayDial(hours: f.hours, colors: dialColors(f), latitude: f.latitude, longitude: f.longitude,
                        selected: $model.selectedIndex, size: 180)
            }
            .padding(.top, 6)

            Spacer(minLength: 16)

            // How it feels
            FeltPanel(felt: felt, showFacts: $showFacts)
                .padding(.bottom, 10)

            if let a = model.attribution {
                WeatherAttributionView(attribution: a)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 14, y: 2)
        .animation(.snappy(duration: 0.25), value: model.selectedIndex)
    }

    /// The one number on screen, kept faint so it never competes with the words.
    /// Tap to switch °F / °C (which also switches wind and rain units in the facts).
    private func temperatureToggle(feelF: Double) -> some View {
        let u = model.units
        return Button { model.toggleUnits() } label: {
            VStack(alignment: .leading, spacing: -6) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(u.degrees(feelF))°")
                        .font(.system(size: 76, weight: .light, design: .serif))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(u.degrees(feelF))))
                    Text(u.symbol)
                        .font(.system(.title3, design: .serif))
                        .opacity(0.7)
                }
                // Always the feels-like temperature, never the thermometer.
                Text("feels")
                    .font(.system(.subheadline, design: .serif).italic())
                    .opacity(0.8)
                    .padding(.leading, 4)
            }
            .foregroundStyle(.white.opacity(0.88))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.3), value: u)
        .sensoryFeedback(.selection, trigger: u)
        .accessibilityLabel("Feels \(u.degrees(feelF)) degrees \(u == .imperial ? "Fahrenheit" : "Celsius")")
        .accessibilityHint("Switches to \(u == .imperial ? "Celsius" : "Fahrenheit")")
    }

    /// One color per hour for the dial, taken from the painting each hour shows.
    private func dialColors(_ f: Forecast) -> [Color] {
        f.hours.prefix(24).map { SceneLibrary.dialColor(for: $0, latitude: f.latitude, longitude: f.longitude) }
    }

    private func timeLabel(_ h: HourSample) -> String {
        if model.selectedIndex == 0 { return "Now" }
        let label = h.date.hourLabel
        return Calendar.current.isDateInToday(h.date) ? label : "\(label) tomorrow"
    }
}

#Preview {
    ContentView()
}
