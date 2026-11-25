import AVFoundation

/// Plays the sea in the picture: five looping recordings, one for each mood from Still to
/// Thundering, blended by how big the sea is right now, so turning the dial from a calm night to a
/// storm swell crossfades from one into the next. It mixes with whatever else is playing, and
/// plays even with the phone on silent, since it only ever starts from the speaker button.
///
/// The recordings (Moon/Sounds) were generated with ElevenLabs Sound Effects; marketing/sea-sound
/// has the script and prompts. SurfSynth is the earlier, recording-free version, kept unused.
final class SeaSound {
    static let shared = SeaSound()

    private static let moods = ["still", "lapping", "rolling", "dancing", "thundering"]
    /// Wave power (height squared times period) at the heart of each mood. Between two, both play.
    private static let centres: [Float] = [1.5, 6, 22, 70, 200]

    private var players: [AVAudioPlayer] = []
    private var mix = [Float](repeating: 0, count: 5)
    private var on = false
    private var lastSet = Date.distantPast
    private var stopWork: DispatchWorkItem?

    private init() {}

    private func load() {
        guard players.isEmpty else { return }
        players = Self.moods.compactMap { mood in
            guard let url = Bundle.main.url(forResource: "sea_\(mood)", withExtension: "m4a"),
                  let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
            p.numberOfLoops = -1
            p.volume = 0
            p.prepareToPlay()
            return p
        }
    }

    /// Tell the sound how big the sea in the picture is right now.
    func follow(hs: Float, period: Float) {
        let power = max(hs * hs * period, 0.01)
        // Where this sea sits along the five moods, on a scale where each step is a multiple.
        var x: Float = 4
        if power <= Self.centres[0] { x = 0 } else {
            for i in 0..<4 where power < Self.centres[i + 1] {
                x = Float(i) + log(power / Self.centres[i]) / log(Self.centres[i + 1] / Self.centres[i])
                break
            }
        }
        for i in 0..<5 { mix[i] = max(0, 1 - abs(x - Float(i))) }
        // Often enough to follow the dial, not so often that every frame restarts a fade.
        guard on, Date().timeIntervalSince(lastSet) > 0.25 else { return }
        apply(over: 0.6)
    }

    private func apply(over seconds: TimeInterval) {
        lastSet = Date()
        guard players.count == 5 else { return }
        for i in 0..<5 { players[i].setVolume(on ? mix[i] : 0, fadeDuration: seconds) }
    }

    func start() {
        stopWork?.cancel()
        load()
        // Playback, not ambient: you tapped the speaker to hear the sea, so it plays even with the
        // phone on silent (as a video would). It still mixes with music instead of stopping it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        // All five run together from the same instant, silent until their mood comes round.
        let at = (players.first?.deviceCurrentTime ?? 0) + 0.05
        for p in players where !p.isPlaying { p.play(atTime: at) }
        on = true
        apply(over: 1.2)
    }

    func stop() {
        on = false
        apply(over: 0.7)
        let work = DispatchWorkItem { [weak self] in self?.players.forEach { $0.pause() } }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }
}
