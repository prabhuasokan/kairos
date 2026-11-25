import Foundation

/// The sound of the sea in the picture, made on the spot from shaped noise (no recordings).
///
/// Surf is noise with a shape: a low boom as a wave lands, a rush of white water, a long hiss as
/// the foam drains back, all over a steady wash from the open sea. Each of the four swell trains
/// in the picture gets its own voice, timed off the same clock as the picture, so the wave you
/// hear land is the one you see reach the sea stack.
///
/// Bigger swell is louder and deeper; a longer period spaces the waves out and lengthens each one.
/// Plain Swift and arithmetic only, so it can run on the audio thread and in a command-line test.
struct SurfSynth {
    /// Each train's period against the forecast one, heading and share of the height: as in Sea.metal.
    static let periods: [Float] = [1.00, 0.88, 1.13, 0.78]
    static let headings: [Float] = [0.26, 0.47, 0.10, 0.64]
    static let weights: [Float] = [1.00, 0.60, 0.50, 0.35]

    // What to play. The picture's clock writes `phase`; between its ticks the synth carries on alone.
    var hs: Float = 1.0                  // significant wave height, metres
    var period: Float = 10               // seconds
    var phase = SIMD4<Float>(0, 1.7, 3.9, 5.1)
    var volume: Float = 0                // 0...1, eased towards `target`
    var target: Float = 0

    // Noise and filter memory.
    private var seed: UInt32 = 0x9E3779B9
    private var brownL: Float = 0, brownR: Float = 0
    private var washL: Float = 0, washR: Float = 0
    private var boom = [Float](repeating: 0, count: 4), boom2 = [Float](repeating: 0, count: 4)
    private var rush = [Float](repeating: 0, count: 4)
    private var hissLow = [Float](repeating: 0, count: 4)
    private var from = [Float](repeating: 0, count: 12), to = [Float](repeating: 0, count: 12)
    private var loud: Float = 0, deep: Float = 0

    private mutating func noise() -> Float {
        seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
        return Float(Int32(bitPattern: seed)) / 2_147_483_648
    }

    /// How far through its landing a train is, 0 at the moment its crest reaches the stack, 1 just before the next.
    private func sinceLanding(_ i: Int) -> Float {
        let T = period * Self.periods[i]
        let k = 2 * Float.pi / min(1.56 * T * T, T * 7.0)
        let along = -7.2 * sin(Self.headings[i]) - 39.5 * cos(Self.headings[i])   // the stack's seaward face
        let theta = along * k - phase[i]
        let u = (Float.pi / 2 - theta) / (2 * .pi)
        return u - u.rounded(.down)
    }

    mutating func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, count: Int, sampleRate: Float) {
        let dt = Float(count) / sampleRate
        // Size of the sea, eased so a turn of the dial swells or settles over a second or so.
        let size = min(max(hs, 0.05), 6)
        loud += (min(0.07 + 0.22 * size.squareRoot(), 0.60) - loud) * min(dt * 1.5, 1)
        deep += (min(size / 3.5, 1) - deep) * min(dt * 1.5, 1)
        let volumeStep = (target - volume) / Float(count) * min(dt * 3, 1)

        // Each train: where its boom, rush and hiss stand now, and where they'll be at the end of this block.
        for j in 0..<12 { from[j] = to[j] }         // no copies here: this runs on the audio thread
        for i in 0..<4 {
            let u = sinceLanding(i)
            let T = period * Self.periods[i]
            let t = u * T                                         // seconds since this wave landed
            let w = Self.weights[i]
            // Boom: a quick thump. Rush: white water, up in half a second, gone in a few. Hiss: foam draining, slow.
            let lead = (1 - u) * T                                // seconds until the next one
            let swellIn = lead < 1.2 ? pow(1 - lead / 1.2, 2) * 0.5 : 0
            let boomNow = exp(-t * 2.2) * min(t / 0.06, 1)
            let rushNow = max(exp(-t / (1.2 + 0.25 * T * 0.3)) * min(t / 0.35, 1), swellIn)
            let hissNow = exp(-t / (2.2 + 0.2 * T)) * min(t / 0.9, 1)
            to[i * 3] = boomNow * w * deep
            to[i * 3 + 1] = rushNow * w * (0.35 + 0.65 * deep)
            to[i * 3 + 2] = hissNow * w * (0.5 + 0.5 * deep)
            phase[i] += 2 * .pi / T * dt                          // carry the clock on until the picture's next tick
            if phase[i] > 2 * .pi { phase[i] -= 2 * .pi }
        }

        // Filter tunings. Bigger seas boom lower and rush darker.
        let boomCut = 1 - exp(-2 * Float.pi * (110 - 45 * deep) / sampleRate)
        let rushCut = 1 - exp(-2 * Float.pi * (1500 - 500 * deep) / sampleRate)
        let hissCut = 1 - exp(-2 * Float.pi * 2600 / sampleRate)
        let washCut = 1 - exp(-2 * Float.pi * (320 + 240 * deep) / sampleRate)

        for n in 0..<count {
            let f = Float(n) / Float(count)
            // The open sea: brown noise, softened. Always there, a little different in each ear.
            let a = noise(), b = noise()
            brownL = (brownL + 0.02 * a) / 1.02
            brownR = (brownR + 0.02 * b) / 1.02
            washL += (brownL * 3.5 - washL) * washCut
            washR += (brownR * 3.5 - washR) * washCut
            var l = washL * (0.10 + 0.10 * deep), r = washR * (0.10 + 0.10 * deep)

            for i in 0..<4 {
                let x = noise()
                let boomLevel = from[i * 3] + (to[i * 3] - from[i * 3]) * f
                let rushLevel = from[i * 3 + 1] + (to[i * 3 + 1] - from[i * 3 + 1]) * f
                let hissLevel = from[i * 3 + 2] + (to[i * 3 + 2] - from[i * 3 + 2]) * f
                boom[i] += (x - boom[i]) * boomCut                // two poles: a soft, low thud
                boom2[i] += (boom[i] - boom2[i]) * boomCut
                rush[i] += (x - rush[i]) * rushCut
                hissLow[i] += (x - hissLow[i]) * hissCut
                let voice = boom2[i] * boomLevel * 22 + rush[i] * rushLevel * 2.6 + (x - hissLow[i]) * hissLevel * 0.42
                // Spread the trains across the stereo field.
                let pan = 0.5 + 0.28 * (Float(i) - 1.5) / 1.5
                l += voice * (1 - pan) * 1.4
                r += voice * pan * 1.4
            }
            volume += volumeStep
            let gain = loud * volume
            left[n] = tanh(l * gain * 1.6)
            right[n] = tanh(r * gain * 1.6)
        }
    }
}
