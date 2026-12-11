// Renders the 1024×1024 app icon: the app's lime "thumbs-up (6)" hand glyph on the dark theme.
// Usage: swift tools/make_icon.swift <output.png>
import AppKit
import CoreGraphics

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError() }

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// Flip to a top-left origin so the geometry matches HandGlyph.swift.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

// Background + dot grid
ctx.setFillColor(color(0x0B0C0E))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
ctx.setFillColor(color(0x454D5E, 0.35))
var y: CGFloat = 32
while y < CGFloat(size) {
    var x: CGFloat = 32
    while x < CGFloat(size) {
        ctx.fillEllipse(in: CGRect(x: x, y: y, width: 6, height: 6))
        x += 64
    }
    y += 64
}

// Glow
let glow = CGGradient(colorsSpace: cs, colors: [color(0xD4FF00, 0.28), color(0xD4FF00, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 540), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 540), endRadius: 470, options: [])

// Centre on the glyph's visual mass (thumb tip ≈ 0.42u … wrist ≈ 1.23u, x ≈ 0.19u … 0.86u).
let u: CGFloat = 700
let ox: CGFloat = 512 - 0.525 * u
let oy: CGFloat = 512 - 0.825 * u
let lime = color(0xD4FF00)
let outline = color(0x0B0C0E, 0.6)
let lineWidth = u * 0.014

func rounded(_ rect: CGRect, _ radius: CGFloat, fill: CGColor, stroke: Bool = true) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    ctx.setFillColor(fill)
    ctx.fillPath()
    if stroke {
        ctx.addPath(path)
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(lineWidth)
        ctx.strokePath()
    }
}

func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: ox + x * u, y: oy + y * u, width: w * u, height: h * u)
}

// Folded fingers
for i in 0..<4 {
    let len: CGFloat = 0.17
    rounded(r(0.2225 + CGFloat(i) * 0.16, 0.76 - len, 0.135, len), 0.0675 * u, fill: lime)
}
// Wrist & palm
rounded(r(0.31, 1.07, 0.44, 0.16), 0.04 * u, fill: color(0xD4FF00, 0.75), stroke: false)
rounded(r(0.2, 0.62, 0.66, 0.5), 0.14 * u, fill: lime)
rounded(r(0.28, 0.74, 0.5, 0.014), 0.007 * u, fill: outline, stroke: false)

// Thumb up (rotated -6° around its base)
ctx.saveGState()
let anchor = CGPoint(x: ox + 0.27 * u, y: oy + 0.9 * u)
ctx.translateBy(x: anchor.x, y: anchor.y)
ctx.rotate(by: -6 * .pi / 180)
let thumbLen: CGFloat = 0.46
rounded(CGRect(x: -0.075 * u, y: -thumbLen * u, width: 0.15 * u, height: thumbLen * u), 0.075 * u, fill: lime)
ctx.restoreGState()

guard let image = ctx.makeImage() else { fatalError("render failed") }
let rep = NSBitmapImageRep(cgImage: image)
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
