// Renders the teaser's closing cards as white text on transparent 1080x2348 PNGs, in the same
// typeface the app uses (the system serif, New York).   swift endcards.swift
import AppKit

let W = 1080, H = 2348
func card(_ text: String, size: CGFloat, weight: NSFont.Weight, tracking: CGFloat, to name: String) {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    let font = NSFont(descriptor: base.fontDescriptor.withDesign(.serif)!, size: size)!
    let para = NSMutableParagraphStyle()
    para.alignment = .center
    let str = NSAttributedString(string: text, attributes: [
        .font: font, .foregroundColor: NSColor.white, .kern: tracking, .paragraphStyle: para])
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let box = str.boundingRect(with: NSSize(width: CGFloat(W) - 160, height: 2000),
                               options: [.usesLineFragmentOrigin])
    // Sit a touch above centre, where the eye rests on a tall screen.
    let y = (CGFloat(H) - box.height) / 2 + CGFloat(H) * 0.03
    str.draw(with: NSRect(x: 80, y: y, width: CGFloat(W) - 160, height: box.height),
             options: [.usesLineFragmentOrigin])
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "frames/end/\(name).png"))
}

card("Not what the weather is.", size: 70, weight: .regular, tracking: 0.2, to: "1")
card("What the weather is for.", size: 70, weight: .regular, tracking: 0.2, to: "2")
card("Kairos", size: 168, weight: .light, tracking: 2, to: "3")
