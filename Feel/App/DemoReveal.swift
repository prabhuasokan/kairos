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

    /// The text with only the letters typed so far visible; the rest keep their place, unseen.
    func text(_ s: String, at start: Double, perSecond: Double = 30) -> Text {
        guard active, t < .infinity else { return Text(s) }
        let typed = t.isFinite ? (t - start) * perSecond : 0
        let n = Int(max(0, min(Double(s.count), typed)))
        if n >= s.count { return Text(s) }
        var a = AttributedString(s)
        let cut = a.index(a.startIndex, offsetByCharacters: n)
        a[cut...].foregroundColor = .clear
        return Text(a)
    }

    /// 0 until `start`, easing up to 1 over `over` seconds.
    func opacity(at start: Double, over: Double = 0.45) -> Double {
        guard active else { return 1 }
        let u = min(1, max(0, (t - start) / over))
        return u * u * (3 - 2 * u)
    }
}
