import SwiftUI
import Observation

/// Filming only: lets the main screen write itself onto the painting, as if typed.
/// Off unless a debug build is launched with `-demoReveal <seconds to wait first>`;
/// otherwise every helper here returns the finished view untouched.
@MainActor
@Observable
final class DemoReveal {
    static let shared = DemoReveal()

    /// Seconds since the reveal began. Infinity means everything is simply shown.
    private(set) var t: Double = .infinity
    private(set) var active = false

    private init() {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "demoReveal") != nil {
            active = true
            t = -.infinity          // nothing shown until the forecast is in
        }
        #endif
    }

    /// Called once the forecast has loaded.
    func begin() {
        #if DEBUG
        guard active, t == -.infinity else { return }
        let wait = max(0, UserDefaults.standard.double(forKey: "demoReveal"))
        let start = Date().addingTimeInterval(wait)
        t = -wait
        Task {
            while t < 30 {
                try? await Task.sleep(for: .milliseconds(16))
                t = Date().timeIntervalSince(start)
            }
            t = .infinity
        }
        #endif
    }

    /// Filming only: `-demoDial <seconds after the forecast loads>` turns the dial by itself with
    /// exact pacing. Round to 4 pm briskly and rest; slowly on to 6 pm and rest; on to 11 pm and stay.
    func playDial(_ select: @escaping (Int) -> Void) async {
        #if DEBUG
        guard UserDefaults.standard.object(forKey: "demoDial") != nil else { return }
        let pause = { (s: Double) in try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }
        await pause(UserDefaults.standard.double(forKey: "demoDial"))
        for i in 1...6 { select(i); await pause(0.17) }      // 10 am -> 4 pm
        await pause(2.2)
        for i in 7...8 { select(i); await pause(0.5) }       // -> 6 pm, slowly
        await pause(1.9)
        for i in 9...13 { select(i); await pause(0.32) }     // -> 11 pm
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

    /// The text with only the letters typed so far visible; the rest keep their place, unseen.
    func text(_ s: String, at start: Double, perSecond: Double = 30) -> Text {
        guard active, t < .infinity else { return Text(s) }
        // Each letter eases in over a few letters' worth of time, so the line arrives like ink
        // spreading, not like keys being struck.
        let soft = 4.0
        let typed = t.isFinite ? (t - start) * perSecond : 0
        if typed >= Double(s.count) + soft { return Text(s) }
        var a = AttributedString(s)
        var i = a.startIndex
        var k = 0.0
        while i < a.endIndex {
            let next = a.index(i, offsetByCharacters: 1)
            let o = min(1, max(0, (typed - k) / soft))
            if o < 1 { a[i..<next].foregroundColor = o <= 0 ? .clear : .white.opacity(o * 0.9) }
            i = next
            k += 1
        }
        return Text(a)
    }

    /// 0 until `start`, easing up to 1 over `over` seconds.
    func opacity(at start: Double, over: Double = 0.45) -> Double {
        guard active else { return 1 }
        let u = min(1, max(0, (t - start) / over))
        return u * u * (3 - 2 * u)
    }
}
