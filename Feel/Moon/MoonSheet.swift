import SwiftUI

/// The moon tonight, and the sea it pulls on. Three parts, top to bottom: the moon and its dial,
/// one card of moon facts, then the sea: how big the waves are, what the tide is doing, and what
/// storms are adding to it. Turn the dial and everything follows. (Sea data is United States only.)
struct MoonSheet: View {
    let place: String
    let latitude: Double
    let longitude: Double
    let timeZone: TimeZone

    @State private var now = Date()
    @State private var hours = 0.0                       // the dial: hours away from now
    @State private var sea = Sea()
    @State private var seaChecked = false
    @State private var day = DayFacts()
    @State private var showWarnings = false
    /// Off until asked for; remembered after that.
    @AppStorage("seaSound") private var seaSound = false
    @Environment(\.scenePhase) private var scenePhase

    /// Filming (`-moonOnly YES`): just the moon, its dial and its card.
    private var moonOnly: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "moonOnly")
        #else
        false
        #endif
    }
    /// Filming (`-seaFilm YES`): the sheet runs a set piece by itself (see the task below). While
    /// `filmStage` is set the sea shows a staged size (0 lapping, 1 rolling, 2 dancing), not the forecast.
    @State private var filmStage: Int?
    @State private var filmKing = false
    private var seaFilm: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "seaFilm")
        #else
        false
        #endif
    }
    private var date: Date { now.addingTimeInterval(hours * 3600) }
    private var atNow: Bool { abs(hours) < 0.26 }
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }
    private var today: DateInterval { DateInterval(start: day.start, duration: 86_400) }

    /// What only changes once a day: when the moon comes up and goes down, and the next full moon.
    private struct DayFacts: Equatable {
        var start = Date.distantPast
        var rise: Date?, set: Date?
        var nextFull = Date.distantFuture
    }

    var body: some View {
        let moon = MoonMath.moment(at: date, latitude: latitude, longitude: longitude)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 0) {
                header
                    .id("top")
                MoonGlobe(moment: moon)
                    .frame(width: 252, height: 252)
                    .padding(.top, 6)
                    .accessibilityLabel("\(moon.phaseName), \(Int((moon.illumination * 100).rounded())) percent lit")
                Text(moon.phaseName)
                    .font(.system(.title2, design: .serif))
                    .padding(.top, 14)
                Text(headline(date))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 2)
                MoonDial(hours: $hours, now: now, timeZone: timeZone, range: -7 * 24...30 * 24)
                    .frame(height: 58)
                    .padding(.top, 14)
                moonCard(moon)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                if !moonOnly {
                    seaSection
                        .padding(.horizontal, 16)
                        .padding(.top, 22)
                        .id("sea")
                }
                Text(credit)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.35))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .opacity(moonOnly ? 0 : 1)
            }
            .padding(.bottom, seaFilm ? 520 : 0)      // room to scroll the sea to the top of the sheet
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: Int((hours / 6).rounded()))
        .onChange(of: calendar.startOfDay(for: date), initial: true) { _, start in refresh(day: start) }
        .task {
            #if DEBUG
            // Filming and tuning: `-moonHours 38` opens the sheet that many hours from now.
            if UserDefaults.standard.object(forKey: "moonHours") != nil { hours = UserDefaults.standard.double(forKey: "moonHours") }
            // (A negative number can't be passed as a launch argument, hence a second name for going back.)
            if UserDefaults.standard.object(forKey: "moonHoursBack") != nil { hours = -UserDefaults.standard.double(forKey: "moonHoursBack") }
            // Filming: `-moonSweepTo 173,271,355 -moonSweepSeconds 5 -moonSweepPause 3.5 -moonSweepDelay 4`
            // turns the dial by itself: easing to each of those hours-from-now in turn, resting at each.
            if let list = UserDefaults.standard.string(forKey: "moonSweepTo") {
                let d = UserDefaults.standard
                let stops = list.split(separator: ",").compactMap { Double($0) }
                let seconds = max(d.double(forKey: "moonSweepSeconds"), 1)
                let wait = d.double(forKey: "moonSweepDelay"), pause = d.double(forKey: "moonSweepPause")
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(wait))
                    for to in stops {
                        let from = hours, began = Date()
                        while true {
                            let t = min(Date().timeIntervalSince(began) / seconds, 1)
                            let eased = t * t * t * (t * (t * 6 - 15) + 10)
                            hours = from + (to - from) * eased
                            if t >= 1 { break }
                            try? await Task.sleep(for: .milliseconds(8))
                        }
                        try? await Task.sleep(for: .seconds(pause))
                    }
                }
            }
            #endif
            sea = await Ocean.sea(latitude: latitude, longitude: longitude)
            seaChecked = true
            #if DEBUG
            if seaFilm { await film(proxy) }
            #endif
        }
        }
    }

    #if DEBUG
    /// The set piece for the sea teaser, run once the sea's data is in:
    /// the sea card in view at a calm (staged) sea; up to the moon, which spins from waxing gibbous
    /// through new and round to waxing gibbous again; back down to the sea, which steps up
    /// lapping, rolling, dancing, and then the real forecast for the chosen hour; last, the king tide lit.
    ///   -seaFilm YES -seaFilmHours 7.5 -seaFilmAt 6     (hours from now for the sea; seconds to wait before starting)
    @MainActor private func film(_ proxy: ScrollViewProxy) async {
        let d = UserDefaults.standard
        let seaHours = d.object(forKey: "seaFilmHours") == nil ? 8 : d.double(forKey: "seaFilmHours")
        func wait(_ s: Double) async { try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }
        filmStage = 0
        hours = seaHours
        await wait(0.6)
        proxy.scrollTo("sea", anchor: .top)
        await wait(d.double(forKey: "seaFilmAt"))
        // The piece starts here.
        await wait(4.0)
        hours = -30                                                  // Monday afternoon: waxing gibbous
        withAnimation(.easeInOut(duration: 0.9)) { proxy.scrollTo("top", anchor: .top) }
        await wait(1.2)
        let from = hours, to = 672.0, seconds = 4.5, began = Date()   // four weeks on: waxing gibbous again
        while true {
            let t = min(Date().timeIntervalSince(began) / seconds, 1)
            hours = from + (to - from) * (t * t * t * (t * (t * 6 - 15) + 10))
            if t >= 1 { break }
            await wait(0.008)
        }
        await wait(0.6)
        withAnimation(.easeInOut(duration: 0.9)) { proxy.scrollTo("sea", anchor: .top) }
        await wait(0.15)
        hours = seaHours
        await wait(0.95)
        await wait(1.2)
        filmStage = 1
        await wait(2.4)
        filmStage = 2
        await wait(2.6)
        filmStage = nil                                              // the real forecast for that hour
        await wait(1.6)
        filmKing = true
    }
    #endif

    private var header: some View {
        HStack {
            Label(place, systemImage: "moon.stars.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(.white.opacity(0.1), in: .capsule)
            Spacer()
            Button {
                withAnimation(.snappy(duration: 0.3)) { now = Date(); hours = 0 }
            } label: {
                Text("Now")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(.white.opacity(atNow ? 0.06 : 0.16), in: .capsule)
            }
            .buttonStyle(.plain)
            .opacity(atNow ? 0.5 : 1)
            .disabled(atNow)
            .accessibilityLabel("Back to now")
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }

    // MARK: The moon, in one card

    private func moonCard(_ moon: MoonMoment) -> some View {
        HStack(spacing: 0) {
            fact(symbol: moon.isWaxing ? "moonphase.waxing.gibbous" : "moonphase.waning.gibbous", tint: .white,
                 value: "\(Int((moon.illumination * 100).rounded()))%", label: moon.isWaxing ? "Lit, waxing" : "Lit, waning")
            factLine
            fact(symbol: "moonrise.fill", tint: .orange, value: day.rise.map(clock) ?? "None", label: "Moonrise")
            factLine
            fact(symbol: "moonset.fill", tint: .indigo, value: day.set.map(clock) ?? "None", label: "Moonset")
            factLine
            fact(symbol: "moonphase.full.moon", tint: .yellow, value: daysUntilFull, label: "Full moon")
        }
        .padding(.vertical, 12)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: 18))
    }

    private var factLine: some View { Rectangle().fill(.white.opacity(0.08)).frame(width: 1, height: 44) }

    private func fact(symbol: String, tint: Color, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(height: 18)
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(value)")
    }

    // MARK: The sea

    /// The waves at the chosen moment: the buoy for right now, the forecast for other times.
    private var swell: (swell: Swell, source: String)? {
        if let stage = filmStage {
            let staged: [(Double, Double)] = [(0.6, 9), (1.2, 13), (2.1, 14)]
            return (Swell(metres: staged[stage].0, seconds: staged[stage].1, fromDegrees: 270), "")
        }
        if atNow, let b = sea.buoy {
            return (b.swell, "Measured now at buoy \(b.id), \(Int((b.kilometresAway * 0.621).rounded())) mi out.")
        }
        if let s = sea.forecast?.swell(at: date) { return (s, "Weather Service forecast.") }
        return nil
    }

    @ViewBuilder
    private var seaSection: some View {
        if let tides = sea.tides {
            VStack(alignment: .leading, spacing: 8) {
                // Where the sea is read: the open-coast beach, and how far it is when it isn't right here.
                Text("THE SEA · \(tides.station.uppercased())"
                     + (tides.kilometresAway > 5 ? " · \(Int((tides.kilometresAway * 0.621).rounded())) MI" : ""))
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .padding(.leading, 4)
                VStack(spacing: 0) {
                    // The sea itself, as it is at the chosen moment.
                    SeaScene(swell: swell?.swell, tideMetres: (tides.height(at: date) ?? 0) * 0.3048,
                             wetMetres: recentHighWater(tides) * 0.3048,
                             moon: MoonMath.moment(at: date, latitude: latitude, longitude: longitude),
                             sunAltitude: SolarPosition.elevation(at: date, latitude: latitude, longitude: longitude),
                             sound: seaSound)
                        .frame(height: 230)
                        .overlay(alignment: .topTrailing) {
                            Button { seaSound.toggle() } label: {
                                Image(systemName: seaSound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                    .font(.footnote.weight(.semibold))
                                    .frame(width: 34, height: 34)
                                    .background(.black.opacity(0.35), in: .circle)
                            }
                            .buttonStyle(.plain)
                            .padding(10)
                            .accessibilityLabel(seaSound ? "Turn the sea's sound off" : "Hear the sea")
                        }
                        .onAppear { if seaSound { SeaSound.shared.start() } }
                        .onDisappear { SeaSound.shared.stop() }
                        .onChange(of: seaSound) { _, on in if on { SeaSound.shared.start() } else { SeaSound.shared.stop() } }
                        .onChange(of: scenePhase) { _, phase in
                            guard seaSound else { return }
                            if phase == .active { SeaSound.shared.start() } else { SeaSound.shared.stop() }
                        }
                    swellRow
                    ForEach(sea.storms) { s in
                        line
                        row(symbol: "hurricane", tint: .orange, title: s.title,
                            detail: "\(Int((s.kilometresAway * 0.621 / 10).rounded()) * 10) mi to the \(s.bearing), winds \(s.windMph) mph. "
                                + "Its swell can reach this coast days ahead of it.", value: "")
                    }
                    if let king = kingTide(tides) {
                        line
                        row(symbol: "crown.fill", tint: .yellow, title: "King tide",
                            detail: "Among the highest tides of the year: \(feet(king.feet)).", value: clock(king.at))
                            .background(Color.yellow.opacity(filmKing ? 0.14 : 0))
                            .animation(.easeInOut(duration: 0.7), value: filmKing)
                    }
                    line
                    tideRow(tides)
                    if filmStage == nil, let best = bestMoment(tides) {
                        line
                        row(symbol: "sparkles", tint: .yellow, title: "Best moment", detail: best.detail, value: best.value)
                    }
                    // Official warnings stay folded away at the bottom: one quiet line until asked for.
                    if !alertsInView.isEmpty {
                        line
                        warnings
                    }
                }
                .background(.white.opacity(0.08))
                .clipShape(.rect(cornerRadius: 18))
            }
        } else if seaChecked {
            row(symbol: "water.waves.slash", tint: .gray, title: "No open sea nearby",
                detail: "Tides and swell show within about 50 miles of a US tide station.", value: "")
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 18))
        }
    }

    private var warnings: some View {
        let list = alertsInView
        return VStack(spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { showWarnings.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 32)
                    Text(list.count == 1 ? list[0].event : "\(list.count) official warnings")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.4))
                        .rotationEffect(.degrees(showWarnings ? 180 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(list.count == 1 ? list[0].event : "\(list.count) official warnings")
            .accessibilityHint(showWarnings ? "Hides the details" : "Shows the details")
            if showWarnings {
                ForEach(list) { a in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.event).font(.footnote.weight(.semibold))
                        Text("\(window(a)) \(a.what)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 56)
                    .padding(.trailing, 12)
                    .padding(.bottom, 10)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var line: some View { Divider().overlay(.white.opacity(0.08)).padding(.leading, 56) }

    private func row(symbol: String, tint: Color, title: String, detail: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.16), in: .rect(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !value.isEmpty {
                Text(value)
                    .font(.system(.title3, design: .rounded).weight(.medium).monospacedDigit())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }

    /// The felt word, large, with the numbers behind it.
    private var swellRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "water.waves")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.cyan)
                .frame(width: 32, height: 32)
                .background(.cyan.opacity(0.16), in: .rect(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                if let s = swell {
                    Text(s.swell.word)
                        .font(.system(.title2, design: .serif))
                    Text("\(Int(s.swell.feet.rounded())) ft waves every \(Int(s.swell.seconds.rounded())) s"
                         + (s.swell.from.map { " from the \($0)" } ?? "") + ". \(s.source)")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Swell").font(.subheadline.weight(.semibold))
                    Text(!seaChecked ? "Asking the buoys..."
                         : date > (sea.forecast?.end ?? .distantPast) && sea.forecast != nil ? "The wave forecast reaches about a week ahead."
                         : hours < 0 ? "No record kept of past swell." : "No wave forecast for this coast just now.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private func tideRow(_ tides: Tides) -> some View {
        let next = tides.next(after: date)
        let height = tides.height(at: date)
        var detail = next.map { "\($0.isHigh ? "High" : "Low") at \(clock($0.at)), \(feet($0.feet))." }
            ?? "Past the end of the tide table."
        // What a storm adds: the live gauge against the table.
        if atNow, let s = sea.surge, abs(s.feet) >= 0.3 {
            detail += " The water is running \(feet(abs(s.feet))) \(s.feet > 0 ? "above" : "below") the tide table."
        }
        return VStack(spacing: 4) {
            row(symbol: next?.isHigh == false ? "arrow.down.to.line" : "arrow.up.to.line", tint: .teal,
                title: next.map { $0.isHigh ? "Tide rising" : "Tide falling" } ?? "Tide",
                detail: detail, value: height.map(feet) ?? "—")
            TideCurve(tides: tides, centre: date)
                .frame(height: 40)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .accessibilityHidden(true)
        }
    }

    /// How high the water has stood in the last eight hours, in feet: the rocks below that are still wet.
    private func recentHighWater(_ tides: Tides) -> Double {
        var top = tides.height(at: date) ?? 0
        for step in 1...16 {
            if let h = tides.height(at: date.addingTimeInterval(-Double(step) * 1800)) { top = max(top, h) }
        }
        return top + 1.0          // waves splash a little higher than the still water
    }

    /// Warnings in force at the chosen moment, or starting within two days of it.
    private var alertsInView: [SeaAlert] {
        sea.alerts.filter { $0.ends > date && $0.onset < date.addingTimeInterval(48 * 3600) }
    }

    private func window(_ a: SeaAlert) -> String {
        a.onset > date ? "From \(dayClock(a.onset)) to \(dayClock(a.ends))." : "Until \(dayClock(a.ends))."
    }

    /// The chosen day's tallest high tide, when it ranks with the year's highest.
    private func kingTide(_ tides: Tides) -> Tides.Turn? {
        tides.highs(in: today).max { $0.feet < $1.feet }.flatMap { $0.feet >= tides.kingFeet ? $0 : nil }
    }

    /// When the waves are worth the trip, the show is best around the day's highest tide in
    /// daylight: the water reaches furthest up the shore just as the swell arrives.
    private func bestMoment(_ tides: Tides) -> (detail: String, value: String)? {
        // Daylight high tides still to come (looking at today, the ones already gone don't count).
        let lit = tides.highs(in: today).filter {
            SolarPosition.elevation(at: $0.at, latitude: latitude, longitude: longitude) > -4
                && $0.at > now.addingTimeInterval(-1800)
        }
        guard let top = lit.max(by: { $0.feet < $1.feet }) else { return nil }
        // The waves at that hour: the buoy if it's within a few hours of now, else the forecast.
        let then = abs(top.at.timeIntervalSince(now)) < 3 * 3600 ? sea.buoy?.swell ?? sea.forecast?.swell(at: top.at)
                                                                  : sea.forecast?.swell(at: top.at)
        guard let then, then.level >= 2 else { return nil }
        return ("\(then.word) waves, \(Int(then.feet.rounded())) ft, on the day's highest daylight tide.", clock(top.at))
    }

    // MARK: Words

    private var daysUntilFull: String {
        let d = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                        to: calendar.startOfDay(for: day.nextFull)).day ?? 0
        return d <= 0 ? "Today" : d == 1 ? "In 1 day" : "In \(d) days"
    }

    private func clock(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone))
    }

    private func dayClock(_ d: Date) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.dateFormat = calendar.component(.minute, from: d) == 0 ? "EEE h a" : "EEE h:mm a"
        return f.string(from: d)
    }

    private func feet(_ v: Double) -> String { String(format: "%.1f ft", v) }

    private func headline(_ d: Date) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.dateFormat = "EEEE, MMMM d 'at' h a"
        return f.string(from: d)
    }

    private var credit: String {
        sea.tides == nil ? "Moon surface: NASA Lunar Reconnaissance Orbiter."
            : "Moon surface: NASA. Tides, gauges and buoys: NOAA. Wave forecast and warnings: National Weather Service."
    }

    private func refresh(day start: Date) {
        let span = DateInterval(start: start, duration: 86_400)
        let r = MoonMath.riseAndSet(in: span, latitude: latitude, longitude: longitude)
        day = DayFacts(start: start, rise: r.rise, set: r.set, nextFull: MoonMath.next(elongation: 180, after: start))
    }
}

/// A ruler of days you drag sideways. Short ticks every two hours, a tall one at each midnight,
/// the day's name at its noon.
struct MoonDial: View {
    @Binding var hours: Double
    let now: Date
    let timeZone: TimeZone
    let range: ClosedRange<Double>

    @State private var grabbed: Double?
    private let perHour = 6.0                            // points

    var body: some View {
        Canvas { ctx, size in
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            let mid = size.width / 2
            let centre = now.addingTimeInterval(hours * 3600)
            let half = size.width / 2 / perHour + 2
            // Walk the even hours on screen.
            var t = Date(timeIntervalSince1970: (centre.addingTimeInterval(-half * 3600).timeIntervalSince1970 / 3600).rounded(.down) * 3600)
            let names = DateFormatter()
            names.timeZone = timeZone
            names.dateFormat = "EEE"
            while t.timeIntervalSince(centre) / 3600 < half {
                let x = mid + t.timeIntervalSince(centre) / 3600 * perHour
                let hour = cal.component(.hour, from: t)
                if hour % 2 == 0 {
                    let fade = 1 - pow(abs(x - mid) / mid, 2.2)
                    let tall = hour == 0
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: tall ? 4 : 11))
                    p.addLine(to: CGPoint(x: x, y: 26))
                    ctx.stroke(p, with: .color(.white.opacity((tall ? 0.7 : 0.3) * fade)), lineWidth: 1)
                    if hour == 12 {
                        let label = cal.isDate(t, inSameDayAs: now) ? "TODAY" : names.string(from: t).uppercased()
                        ctx.draw(Text(label).font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5 * fade)), at: CGPoint(x: x, y: 44))
                    }
                }
                t = t.addingTimeInterval(3600)
            }
            // The needle.
            var needle = Path()
            needle.move(to: CGPoint(x: mid, y: 0))
            needle.addLine(to: CGPoint(x: mid, y: 30))
            ctx.stroke(needle, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { g in
                    let from = grabbed ?? hours
                    grabbed = from
                    hours = min(max(from - g.translation.width / perHour, range.lowerBound), range.upperBound)
                }
                .onEnded { _ in grabbed = nil }
        )
        .accessibilityElement()
        .accessibilityLabel("Day dial")
        .accessibilityValue(hours == 0 ? "Now" : "\(Int(abs(hours) / 24)) days \(hours > 0 ? "ahead" : "back")")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 24.0 : -24.0
            hours = min(max(hours + step, range.lowerBound), range.upperBound)
        }
    }
}

/// The tide a day either side of the chosen moment, with a dot where the water is now.
struct TideCurve: View {
    let tides: Tides
    let centre: Date

    var body: some View {
        Canvas { ctx, size in
            let span = 24.0 * 3600                        // seconds each side
            let lo = tides.lowest - 0.3, hi = tides.highest + 0.3
            func y(_ ft: Double) -> Double { size.height - (ft - lo) / (hi - lo) * size.height }
            var line = Path(), started = false
            for step in 0...96 {
                let d = centre.addingTimeInterval(-span + Double(step) / 96 * 2 * span)
                guard let ft = tides.height(at: d) else { continue }
                let p = CGPoint(x: Double(step) / 96 * size.width, y: y(ft))
                if started { line.addLine(to: p) } else { line.move(to: p); started = true }
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [.teal.opacity(0.35), .teal.opacity(0.02)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(.teal.opacity(0.9)), lineWidth: 1.5)
            if let ft = tides.height(at: centre) {
                let c = CGPoint(x: size.width / 2, y: y(ft))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(.white))
            }
        }
    }
}
