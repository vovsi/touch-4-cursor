// Renders the app icon: the three window buttons in an arc around the cursor.
// Usage: swift scripts/make-icon.swift <output-dir>   (writes AppIcon.iconset PNGs)
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}

/// Glass-like button in the macOS 27 style: flat color, glow at the bottom, bright rim.
func drawButton(_ ctx: CGContext, center: CGPoint, radius: CGFloat, base: UInt32, glow: UInt32, rim: UInt32) {
    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x05071C, 0.55))
    ctx.setFillColor(color(base))
    ctx.fillEllipse(in: rect)
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addEllipse(in: rect)
    ctx.clip()
    let glowCenter = CGPoint(x: center.x, y: center.y - radius * 0.6)
    ctx.drawRadialGradient(gradient([color(glow), color(glow, 0)]),
                           startCenter: glowCenter, startRadius: 0,
                           endCenter: glowCenter, endRadius: radius * 0.95, options: [])
    // The rim is brightest at the top and bottom and fades towards the sides.
    let width = radius * 0.08
    ctx.addEllipse(in: rect)
    ctx.addEllipse(in: rect.insetBy(dx: width * 0.55, dy: width))
    ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(gradient([color(rim), color(rim, 0.25), color(rim)]),
                           start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
    ctx.restoreGState()
}

/// The arrow cursor with its tip at `tip`.
func drawCursor(_ ctx: CGContext, tip: CGPoint, scale: CGFloat) {
    let outline: [(CGFloat, CGFloat)] = [
        (0, 0), (0, -17), (3.9, -13.4), (6.5, -19.4), (9.5, -18.1), (6.9, -12.2), (12.2, -12.2),
    ]
    let path = CGMutablePath()
    path.addLines(between: outline.map { CGPoint(x: tip.x + $0.0 * scale, y: tip.y + $0.1 * scale) })
    path.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x05071C, 0.6))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.addPath(path)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineJoin(.round)
    ctx.setLineWidth(scale * 1.3)
    ctx.drawPath(using: .fillStroke)
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

func render(size: Int) -> Data {
    let canvas: CGFloat = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)

    // Background squircle (macOS grid: 824pt body inside a 1024pt canvas).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.30))
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(0x1B1F4B))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([color(0x4B3FB5), color(0x26307F), color(0x131A45)]),
                           start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY),
                           options: [])
    // Soft top highlight.
    ctx.drawRadialGradient(gradient([color(0xFFFFFF, 0.20), color(0xFFFFFF, 0)]),
                           startCenter: CGPoint(x: 340, y: 900), startRadius: 0,
                           endCenter: CGPoint(x: 340, y: 900), endRadius: 520, options: [])

    // Same layout as the real menu: 150, 90 and 30 degrees around the cursor.
    let center = CGPoint(x: 512, y: 482)
    let distance: CGFloat = 254
    let radius: CGFloat = 98
    let buttons: [(degrees: CGFloat, base: UInt32, glow: UInt32, rim: UInt32)] = [
        (150, 0xF9564B, 0xF07A70, 0xFFB4AC), (90, 0xFFB700, 0xFFD53A, 0xFFF08A), (30, 0x0FBF0A, 0x5BCB47, 0x9CF08C),
    ]
    for button in buttons {
        let angle = button.degrees * .pi / 180
        drawButton(ctx, center: CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance),
                   radius: radius, base: button.base, glow: button.glow, rim: button.rim)
    }
    drawCursor(ctx, tip: CGPoint(x: center.x - 62, y: center.y + 22), scale: 15.5)
    ctx.restoreGState()

    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(name: String, px: Int)] = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
    ("512x512", 512), ("512x512@2x", 1024),
]
for entry in sizes {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("icon_\(entry.name).png")
    try render(size: entry.px).write(to: url)
}
