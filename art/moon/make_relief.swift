// Turns NASA's lunar elevation map into the relief map the moon in the app is lit with.
//
//   in:  art/moon/nasa/ldem_16_uint.tif   5760 x 2880, 16-bit, half-metres above the lowest point
//        (NASA SVS "CGI Moon Kit", from the Lunar Orbiter Laser Altimeter; public domain)
//   out: a 4096 x 2048 normal map: for every spot, which way the ground faces. Red = tilt to the
//        east, green = tilt to the north, blue = straight up.
//
//   swiftc -O art/moon/make_relief.swift -o /tmp/make_relief && /tmp/make_relief art/moon/nasa/ldem_16_uint.tif /tmp/moon_relief.png [steepness]
//   sips -s format jpeg -s formatOptions 92 /tmp/moon_relief.png --out Feel/Moon/moon_relief.jpg
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let image = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let W = image.width, H = image.height
// Slopes on the moon are gentle from orbit; lean them a little so craters read at phone size.
let steep = args.count > 3 ? Double(args[3])! : 2.0

// The elevations, as 16-bit numbers, read straight from the file's pixels (drawing them through a
// colour space would bend the heights).
precondition(image.bitsPerComponent == 16 && image.bitsPerPixel == 16, "expected 16-bit grey")
let data = image.dataProvider!.data! as Data
let rowBytes = image.bytesPerRow
let little = image.byteOrderInfo == .order16Little
var raw = [UInt16](repeating: 0, count: W * H)
data.withUnsafeBytes { buf in
    for y in 0..<H {
        for x in 0..<W {
            let a = UInt16(buf[y * rowBytes + x * 2]), b = UInt16(buf[y * rowBytes + x * 2 + 1])
            raw[y * W + x] = little ? (b << 8 | a) : (a << 8 | b)
        }
    }
}
print("elevation range (half-metres):", raw.min()!, raw.max()!)

func h(_ x: Int, _ y: Int) -> Double {            // metres; wraps east-west, clamps at the poles
    Double(raw[min(max(y, 0), H - 1) * W + ((x % W) + W) % W]) * 0.5
}

let OW = 4096, OH = 2048
let metresPerPixel = 2 * Double.pi * 1_737_400 / Double(W)      // at the equator
var out = [UInt8](repeating: 255, count: OW * OH * 4)
for oy in 0..<OH {
    let y = Int((Double(oy) + 0.5) / Double(OH) * Double(H))
    let lat = (0.5 - (Double(oy) + 0.5) / Double(OH)) * Double.pi
    let shrink = max(cos(lat), 0.06)               // a degree of longitude is shorter near the poles
    for ox in 0..<OW {
        let x = Int((Double(ox) + 0.5) / Double(OW) * Double(W))
        // A small smoothing kernel (Sobel) so single-pixel noise doesn't sparkle.
        var east = 0.0, north = 0.0
        for k in -1...1 {
            let w = k == 0 ? 2.0 : 1.0
            east += w * (h(x + 1, y + k) - h(x - 1, y + k))
            north += w * (h(x + k, y - 1) - h(x + k, y + 1))     // rows run north to south
        }
        let sx = east / 8 / (metresPerPixel * shrink) * steep
        let sy = north / 8 / metresPerPixel * steep
        let len = (sx * sx + sy * sy + 1).squareRoot()
        let i = (oy * OW + ox) * 4
        out[i] = UInt8(max(0, min(255, (-sx / len * 0.5 + 0.5) * 255)))
        out[i + 1] = UInt8(max(0, min(255, (-sy / len * 0.5 + 0.5) * 255)))
        out[i + 2] = UInt8(max(0, min(255, (1 / len * 0.5 + 0.5) * 255)))
    }
}
let ctx = out.withUnsafeMutableBytes { buf in
    CGContext(data: buf.baseAddress, width: OW, height: OH, bitsPerComponent: 8, bytesPerRow: OW * 4,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
}
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx, nil)
CGImageDestinationFinalize(dest)
print("wrote", args[2])
