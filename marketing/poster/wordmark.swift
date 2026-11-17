// Sets the word "Kairos" across the crescent poster (out/crescent.png), in the app's own typeface
// (the system serif, New York). The golden ring always passes in front of the word. Three ways:
//   split    K in night blue outside the ring, "airos" in warm white inside it
//   windows  capitals cut out as windows: each letter shows the other side's weather through it
//   ring     capitals, evenly spaced and centred, with the O drawn as the logo itself: a small
//            golden ring with its sunburst. The word lies over the big ring and changes colour
//            exactly where the ring's inner edge crosses it: night blue outside, warm white inside
//   swiftc -O wordmark.swift -o /tmp/wordmark && /tmp/wordmark . windows
import AppKit
import CoreText

let here = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let mode = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "split"
let src = NSImage(contentsOf: here.appendingPathComponent("out/crescent.png"))!
let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let W = cg.width, H = cg.height
let k = CGFloat(W) / 781.0                       // the ring was measured on a 781-wide copy

// The big ring: centre and radius of the middle of the golden band, in pixels from the top left.
let ringX = 780 * k, ringY = 697 * k, ringR = 585 * k

let caps = mode != "split"
let SIZE: CGFloat = mode == "ring" ? 272 : caps ? 300 : 372
let WEIGHT: NSFont.Weight = mode == "windows" ? .semibold : .light
let BASE: CGFloat = 0.415                        // baseline, as a share of the height from the top
let K_LEFT: CGFloat = caps ? 0.055 : 0.060, REST_LEFT: CGFloat = 0.335, REST_RIGHT: CGFloat = 0.945
let NIGHT = (r: 0.07, g: 0.09, b: 0.30)          // the K, on the sunlit side
let WARM = (r: 1.00, g: 0.97, b: 0.90)           // the rest, on the night side

func bitmap() -> CGContext {
    CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

let font: NSFont = {
    let base = NSFont.systemFont(ofSize: SIZE, weight: WEIGHT)
    return NSFont(descriptor: base.fontDescriptor.withDesign(.serif)!, size: SIZE)!
}()
func line(_ s: String) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
        .font: font, .foregroundColor: NSColor.white]))
}

// The picture, the word as white on clear, and (for "ring") the little golden O in full colour.
let art = bitmap()
art.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
let ink = bitmap()
let gold = bitmap()
let baseline = CGFloat(H) * (1 - BASE)
func bounds(_ l: CTLine) -> CGRect {
    ink.textPosition = .zero                     // image bounds are measured from the text position
    return CTLineGetImageBounds(l, ink)
}
func put(_ s: String, left: CGFloat) {
    let l = line(s), b = bounds(l)
    ink.textPosition = CGPoint(x: left - b.minX, y: baseline)
    CTLineDraw(l, ink)
}

/// The logo as a letter: a golden crescent ring, thick at the upper left and a hair at the lower
/// right, with a sunburst where it is brightest.
func littleRing(centre c: CGPoint, radius r: CGFloat) {
    let g = gold
    let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
    func glow(_ at: CGPoint, _ radius: CGFloat, _ colours: [CGColor], _ stops: [CGFloat]) {
        let grad = CGGradient(colorsSpace: rgb, colors: colours as CFArray, locations: stops)!
        g.drawRadialGradient(grad, startCenter: at, startRadius: 0, endCenter: at, endRadius: radius, options: [])
    }
    let amber = CGColor(srgbRed: 1, green: 0.72, blue: 0.25, alpha: 1)
    let pale = CGColor(srgbRed: 1, green: 0.93, blue: 0.62, alpha: 1)
    let clear = CGColor(srgbRed: 1, green: 0.72, blue: 0.25, alpha: 0)
    // a soft halo round the whole ring
    g.saveGState()
    g.setShadow(offset: .zero, blur: r * 0.22, color: CGColor(srgbRed: 1, green: 0.66, blue: 0.2, alpha: 0.9))
    // the crescent: a disc with a slightly smaller disc, pushed down and right, taken out of it
    let path = CGMutablePath()
    path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    let inner = r * 0.955, push = r * 0.075
    path.addEllipse(in: CGRect(x: c.x + push * 0.72 - inner, y: c.y - push * 0.72 - inner, width: 2 * inner, height: 2 * inner))
    g.addPath(path)
    g.setFillColor(pale)
    g.fillPath(using: .evenOdd)
    g.restoreGState()
    // the sunburst, on the upper left of the ring
    let sun = CGPoint(x: c.x - r * 0.72, y: c.y + r * 0.66)
    glow(sun, r * 0.62, [CGColor(srgbRed: 1, green: 0.8, blue: 0.4, alpha: 0.55), clear], [0, 1])
    glow(sun, r * 0.2, [CGColor(srgbRed: 1, green: 1, blue: 0.95, alpha: 1), CGColor(srgbRed: 1, green: 0.9, blue: 0.6, alpha: 0)], [0.2, 1])
    for (dx, dy, len) in [(1.0, 0.0, 1.25), (0.0, 1.0, 1.05), (0.71, 0.71, 0.42), (0.71, -0.71, 0.42)] {
        let L = r * len, t = r * 0.022
        let ray = CGMutablePath()
        ray.move(to: CGPoint(x: sun.x - dx * L, y: sun.y - dy * L))
        ray.addLine(to: CGPoint(x: sun.x - dy * t, y: sun.y + dx * t))
        ray.addLine(to: CGPoint(x: sun.x + dx * L, y: sun.y + dy * L))
        ray.addLine(to: CGPoint(x: sun.x + dy * t, y: sun.y - dx * t))
        ray.closeSubpath()
        g.addPath(ray)
        g.setFillColor(CGColor(srgbRed: 1, green: 0.95, blue: 0.8, alpha: 0.95))
        g.fillPath()
    }
    _ = amber
}

// Lay the word out: the K outside the ring, the rest spread evenly across the inside.
let centred = mode == "ring"
let WORD_WIDTH: CGFloat = 0.80                   // centred: the word's share of the poster's width
if !centred { put("K", left: CGFloat(W) * K_LEFT) }
let rest = (centred ? "KAIROS" : caps ? "AIROS" : "airos").map(String.init)
let widths = rest.map { bounds(line($0)).width }
let room = CGFloat(W) * (centred ? WORD_WIDTH : REST_RIGHT - REST_LEFT)
let capHeight = bounds(line("H")).height
let oWidth = mode == "ring" ? capHeight * 1.02 : 0
let total = zip(rest, widths).reduce(CGFloat(0)) { $0 + (mode == "ring" && $1.0 == "O" ? oWidth : $1.1) }
let gap = (room - total) / CGFloat(rest.count - 1)
var x = centred ? CGFloat(W) * (1 - WORD_WIDTH) / 2 : CGFloat(W) * REST_LEFT
for (s, w) in zip(rest, widths) {
    if mode == "ring" && s == "O" {
        littleRing(centre: CGPoint(x: x + oWidth / 2, y: baseline + capHeight / 2), radius: oWidth / 2)
        x += oWidth + gap
    } else {
        put(s, left: x)
        x += w + gap
    }
}

let a = art.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
let t = ink.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
let o = gold.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
let original = [UInt8](UnsafeBufferPointer(start: a, count: W * H * 4))
func sample(_ x: Double, _ y: Double) -> (r: Double, g: Double, b: Double) {
    let xi = min(W - 1, max(0, Int(x))), yi = min(H - 1, max(0, Int(y)))
    let i = (yi * W + xi) * 4
    return (Double(original[i]) / 255, Double(original[i + 1]) / 255, Double(original[i + 2]) / 255)
}
for y in 0..<H {
    for x in 0..<W {
        let i = (y * W + x) * 4
        var cover = Double(t[i + 3]) / 255
        let r = Double(a[i]) / 255, g = Double(a[i + 1]) / 255, b = Double(a[i + 2]) / 255
        var out = (r: r, g: g, b: b)
        if cover > 0 {
            let d = hypot(Double(x) - Double(ringX), Double(y) - Double(ringY)) - Double(ringR)
            // The golden band stays in front of the word: bright, yellow, and near the ring's line.
            if !centred && abs(d) < Double(60 * k) {
                let band = min(1, max(0, (min(r, g) - b - 0.10) / 0.18)) * min(1, max(0, (g - 0.62) / 0.12))
                cover *= 1 - band
            }
            var c = d > 0 ? NIGHT : WARM
            if centred && abs(d) < Double(90 * k) {
                // Near the ring, let the painting decide: over night sky the letter is warm white,
                // over the golden band or the sunset it is night blue. Averaged so stars don't count.
                var blue = 0.0
                for dy in stride(from: -6, through: 6, by: 3) {
                    for dx in stride(from: -6, through: 6, by: 3) {
                        let p = sample(Double(x + dx), Double(y + dy))
                        blue += p.b - max(p.r, p.g)
                    }
                }
                let u = min(1, max(0, (blue / 25 - 0.05) / 0.025))     // a crisp edge, not a fade
                c = (NIGHT.r + (WARM.r - NIGHT.r) * u, NIGHT.g + (WARM.g - NIGHT.g) * u, NIGHT.b + (WARM.b - NIGHT.b) * u)
            }
            if mode == "windows" {
                // Outside the ring a letter looks through to the stars; inside it, to the sunset.
                c = d > 0 ? sample(Double(x) + 0.45 * Double(W), Double(y) - 0.12 * Double(H))
                          : sample((Double(x) - 0.33 * Double(W)) * 0.85, Double(y) + 0.42 * Double(H))
                if d <= 0 { c = (min(1, c.r * 1.08 + 0.04), min(1, c.g * 1.08 + 0.04), min(1, c.b * 1.05 + 0.03)) }
            }
            out = (r * (1 - cover) + c.r * cover, g * (1 - cover) + c.g * cover, b * (1 - cover) + c.b * cover)
        }
        let oa = Double(o[i + 3]) / 255           // the little ring, already premultiplied
        if oa > 0 {
            out = (min(1, out.r * (1 - oa) + Double(o[i]) / 255), min(1, out.g * (1 - oa) + Double(o[i + 1]) / 255),
                   min(1, out.b * (1 - oa) + Double(o[i + 2]) / 255))
        }
        a[i] = UInt8(out.r * 255); a[i + 1] = UInt8(out.g * 255); a[i + 2] = UInt8(out.b * 255)
    }
}
let name = mode == "split" ? "crescent_kairos" : "crescent_kairos_\(mode)"
let rep = NSBitmapImageRep(cgImage: art.makeImage()!)
try! rep.representation(using: .png, properties: [:])!
    .write(to: here.appendingPathComponent("out/\(name).png"))
print("out/\(name).png  \(W)x\(H)")
