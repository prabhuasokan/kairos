import SwiftUI
import Observation

/// Filming only: lets the main screen write itself onto the painting.
/// Off unless a debug build is launched with `-demoReveal <seconds to wait first>`;
/// otherwise every helper here returns the finished view untouched.
@MainActor
@Observable
final class DemoReveal {
    static let shared = DemoReveal()

    /// When the reveal starts. Nil until the forecast is in, so nothing shows before then.
    private(set) var startDate: Date?
    private(set) var active = false
    private var speed = 1.0

    private init() {
        #if DEBUG
        active = UserDefaults.standard.object(forKey: "demoReveal") != nil
        let asked = UserDefaults.standard.double(forKey: "demoRevealSpeed")
        if asked > 0 { speed = asked }
        #endif
    }

    /// Called once the forecast has loaded.
    func begin() {
        #if DEBUG
        guard active, startDate == nil else { return }
        startDate = Date().addingTimeInterval(max(0, UserDefaults.standard.double(forKey: "demoReveal")))
        Task {
            try? await Task.sleep(for: .seconds(40))
            active = false          // back to the plain views once it has all played
        }
        #endif
    }

    /// When each part comes in, in seconds. Parts a forecast doesn't have (the meaning, what's
    /// coming) leave no gap: whatever is next simply follows on.
    struct Cues {
        var headline = 1.6, meaning = 2.6, trend = 3.1, card = 4.3, lines = 5.0, frame = 7.0
    }

    func cues(for felt: FeltWeather) -> Cues {
        var c = Cues()
        var t = c.headline + 1.0                       // the headline has rolled in
        if felt.meaning != nil { c.meaning = t; t += 0.7 }
        if felt.trend != nil { c.trend = t + 0.5; t = c.trend + 0.9 }
        c.card = t + 0.3
        c.lines = c.card + 0.7
        c.frame = c.lines + Double(max(felt.facts.count - 1, 0)) * 0.26 + 0.7
        return c
    }

    /// 0 before `start` seconds into the reveal, easing to 1 over `over` seconds.
    func progress(at now: Date, start: Double, over: Double) -> Double {
        guard let startDate else { return 0 }
        // `-demoRevealSpeed 1.6` plays the whole sequence that much faster.
        let u = min(1, max(0, (now.timeIntervalSince(startDate) * speed - start) / over))
        return u * u * (3 - 2 * u)
    }

    /// Filming only: `-demoDial <seconds after the forecast loads>` turns the dial by itself with
    /// exact pacing. Briskly round to the first stop and rest; slowly on to the second and rest;
    /// on to the third and stay. `-demoDialStops 7,10,21` picks the stops (hours after now);
    /// the legs always take the same time, however many hours they cross.
    func playDial(_ select: @escaping (Int) -> Void) async {
        #if DEBUG
        guard UserDefaults.standard.object(forKey: "demoDial") != nil else { return }
        let asked = (UserDefaults.standard.string(forKey: "demoDialStops") ?? "")
            .split(separator: ",").compactMap { Int($0) }
        let stops = asked.count == 3 ? asked : [6, 8, 13]          // New York: 4 pm, 6 pm, 11 pm
        let pause = { (s: Double) in try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }
        await pause(UserDefaults.standard.double(forKey: "demoDial"))
        var at = 0
        for (stop, (leg, rest)) in zip(stops, [(1.02, 2.2), (1.0, 1.9), (1.6, 0.0)]) {
            let hours = Array((at + 1)...max(stop, at + 1))
            for i in hours { select(i); await pause(leg / Double(hours.count)) }
            await pause(rest)
            at = stop
        }
        #endif
    }

    /// True for the moment a filmed "tap" lands on the Why button, so the screen can show it.
    private(set) var whyPressed = false

    /// Filming only: `-demoWhy <seconds after the forecast loads>` shows a tap landing on the Why
    /// button, then opens the card as a real tap would.
    func playWhy(_ open: @escaping () -> Void) async {
        #if DEBUG
        guard UserDefaults.standard.object(forKey: "demoWhy") != nil else { return }
        try? await Task.sleep(for: .milliseconds(Int(UserDefaults.standard.double(forKey: "demoWhy") * 1000)))
        withAnimation(.easeOut(duration: 0.18)) { whyPressed = true }
        try? await Task.sleep(for: .milliseconds(420))
        withAnimation(.easeOut(duration: 0.3)) { whyPressed = false }
        open()
        #endif
    }

    /// True while a filmed glimpse of the numbers side of the card is showing.
    private(set) var flipped = false

    /// Filming only: `-demoFlip <seconds after the forecast loads>` turns the card over to its
    /// numbers, rests there for half a second, and turns it back.
    func playFlip() async {
        #if DEBUG
        guard UserDefaults.standard.object(forKey: "demoFlip") != nil else { return }
        try? await Task.sleep(for: .milliseconds(Int(UserDefaults.standard.double(forKey: "demoFlip") * 1000)))
        let turn = Animation.spring(response: 0.45, dampingFraction: 0.86)
        withAnimation(turn) { flipped = true }
        try? await Task.sleep(for: .milliseconds(950))      // the turn, then half a second
        withAnimation(turn) { flipped = false }
        #endif
    }

    /// Where the filming-only wipe is touching the glass right now, in screen points.
    private(set) var wipe: CGPoint?

    /// Filming only: `-demoWipe <seconds after the forecast loads>` wipes the fog off the glass in
    /// three easy strokes, like the side of a hand, at exactly the same pace every take.
    func playWipe(in size: CGSize) async {
        #if DEBUG
        guard UserDefaults.standard.object(forKey: "demoWipe") != nil else { return }
        try? await Task.sleep(for: .milliseconds(Int(UserDefaults.standard.double(forKey: "demoWipe") * 1000)))
        let strokes = 3, each = 0.62, gap = 0.10
        for k in 0..<strokes {
            let y0 = size.height * (0.33 + 0.11 * Double(k))
            let began = Date()
            while true {
                let u = min(1, Date().timeIntervalSince(began) / each)
                let e = u * u * (3 - 2 * u)
                let across = k % 2 == 0 ? e : 1 - e
                let p = CGPoint(x: size.width * (0.08 + 0.84 * across),
                                y: y0 + size.height * 0.035 * sin(u * .pi) + size.height * 0.05 * u)
                // The glass remembers 64 touches; space them so all three strokes stay wiped.
                if let last = wipe, hypot(last.x - p.x, last.y - p.y) < 18, u < 1 {} else { wipe = p }
                if u >= 1 { break }
                try? await Task.sleep(for: .milliseconds(8))
            }
            try? await Task.sleep(for: .milliseconds(Int(gap * 1000)))
        }
        wipe = nil
        #endif
    }

}

/// Filming only. `rollIn` uncovers a view from its leading edge behind a soft edge, in step with
/// the display, so a line of text arrives in one smooth pass. `fadeIn` simply fades it up.
/// Both leave the view untouched unless the reveal is running.
private struct RevealMask: ViewModifier {
    let start: Double
    let over: Double
    let roll: Bool

    func body(content: Content) -> some View {
        let reveal = DemoReveal.shared
        if reveal.active {
            content.mask {
                TimelineView(.animation) { ctx in
                    let p = reveal.progress(at: ctx.date, start: start, over: over)
                    if roll {
                        let soft = 0.35
                        let edge = p * (1 + soft)
                        LinearGradient(stops: [.init(color: .black, location: max(0, edge - soft)),
                                               .init(color: .clear, location: min(1, edge))],
                                       startPoint: .leading, endPoint: .trailing)
                            .opacity(p >= 1 ? 0 : 1)
                            .overlay(Color.black.opacity(p >= 1 ? 1 : 0))
                    } else {
                        Color.black.opacity(p)
                    }
                }
                .padding(-24)       // glass and shadows reach past the view's own bounds
            }
        } else {
            content
        }
    }
}

extension View {
    func rollIn(at start: Double, over: Double = 0.7) -> some View {
        modifier(RevealMask(start: start, over: over, roll: true))
    }

    func fadeIn(at start: Double, over: Double = 0.5) -> some View {
        modifier(RevealMask(start: start, over: over, roll: false))
    }
}
