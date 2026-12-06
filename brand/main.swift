// Draws the app icon and the mark. Run through ./build.sh, which passes the iconset and brand folders.
import AppKit
import SwiftUI

let space = CGColorSpace(name: CGColorSpace.sRGB)!
// The halo is a deeper orange than the lamp, its core nearly white.
let halo: UInt32 = 0xFF9A2E, core: UInt32 = 0xFFE2B0
let snow = Brand.snow, lamplight = Brand.lamplight

/// A soft disc: `stops` are (distance from the centre 0...1, alpha).
func glow(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, radius: CGFloat, _ hex: UInt32, _ stops: [(CGFloat, CGFloat)]) {
    let colors = stops.map { Brand.color(hex, alpha: $0.1) } as CFArray
    let gradient = CGGradient(colorsSpace: space, colors: colors, locations: stops.map(\.0))!
    let centre = CGPoint(x: x, y: y)
    ctx.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
}

/// The icon on Apple's 1024 grid: an 824 tile with continuous corners and the template's shadow.
func icon(side: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(side) / 1024
    ctx.scaleBy(x: scale, y: scale)
    let tile = RoundedRectangle(cornerRadius: 185.4, style: .continuous)
        .path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 20 * scale, color: CGColor(gray: 0, alpha: 0.3))
    ctx.addPath(tile)
    ctx.setFillColor(Brand.color(Brand.night))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(tile)
    ctx.clip()
    // A lighter sky and a faint rim keep the tile apart from a dark Dock or desktop.
    let sky = CGGradient(colorsSpace: space, colors: [Brand.color(0x1A2A5C), Brand.color(Brand.night)] as CFArray, locations: [0, 0.75])!
    ctx.drawLinearGradient(sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [.drawsAfterEndLocation])
    ctx.addPath(tile)
    ctx.setStrokeColor(Brand.color(Brand.snow, alpha: 0.14))
    ctx.setLineWidth(6)
    ctx.strokePath()

    // Below 128 px the far flakes and the second branch turn to noise, so small sizes drop them.
    let detailed = side >= 128
    let lamp = CGPoint(x: 300, y: 292)
    // Screen keeps the halos light instead of mixing amber and navy to brown.
    ctx.setBlendMode(.screen)
    glow(ctx, lamp.x, lamp.y, radius: 400, halo, [(0, 0.75), (0.22, 0.34), (0.55, 0.1), (1, 0)])
    if detailed {
        glow(ctx, lamp.x, lamp.y, radius: 46, core, [(0, 1), (0.45, 0.9), (1, 0)])
        glow(ctx, 760, 236, radius: 150, halo, [(0, 0.5), (0.3, 0.16), (1, 0)])
        glow(ctx, 760, 236, radius: 17, core, [(0, 1), (0.45, 0.8), (1, 0)])
    }
    ctx.setBlendMode(.normal)
    if detailed {
        // Far flakes: x, y, radius, alpha.
        for (x, y, r, a) in [(236, 760, 13, 0.8), (392, 838, 8, 0.6), (640, 806, 15, 0.7), (806, 668, 9, 0.75),
                             (196, 640, 9, 0.6), (840, 430, 12, 0.5), (560, 190, 10, 0.7), (260, 214, 8, 0.5),
                             (700, 600, 7, 0.6), (430, 150, 6, 0.5)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            glow(ctx, x, y, radius: r, snow, [(0, a), (0.5, a * 0.8), (1, 0)])
        }
        // Near flakes, out of focus.
        glow(ctx, 838, 842, radius: 92, snow, [(0, 0.3), (0.6, 0.22), (1, 0)])
        glow(ctx, 138, 486, radius: 64, snow, [(0, 0.22), (0.6, 0.16), (1, 0)])
    }

    // The crystal, coloured by the lamp where it passes it.
    let radius: CGFloat = detailed ? 262 : 290
    ctx.translateBy(x: 512, y: 512)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.addPath(Mark.path(radius: radius, branches: detailed ? Mark.full : side >= 32 ? Mark.small : []))
    ctx.setStrokeColor(Brand.color(snow))
    ctx.setLineWidth(Mark.lineWidth(radius: radius, small: !detailed))
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.setBlendMode(.sourceAtop)
    glow(ctx, lamp.x - 512, lamp.y - 512, radius: 420, lamplight, [(0, 0.95), (0.35, 0.6), (1, 0)])
    ctx.endTransparencyLayer()
    return ctx.makeImage()!
}

func write(_ image: CGImage, _ path: String) {
    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
}

let iconset = CommandLine.arguments[1], brand = CommandLine.arguments[2]
try! FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    write(icon(side: points), "\(iconset)/icon_\(points)x\(points).png")
    write(icon(side: points * 2), "\(iconset)/icon_\(points)x\(points)@2x.png")
}
write(icon(side: 1024), "\(brand)/icon.png")
write(icon(side: 64), "\(brand)/icon-small.png")

// The mark as SVG, in the colour of the text around it.
func svg(_ branches: [Mark.Branch], small: Bool) -> String {
    let lines = Mark.strokes(radius: 100, branches: branches).map {
        String(format: "<path d=\"M%.2f %.2fL%.2f %.2f\"/>", $0.from.x, -$0.from.y, $0.to.x, -$0.to.y)
    }.joined()
    let width = Mark.lineWidth(radius: 100, small: small)
    return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-112 -112 224 224\" fill=\"none\" stroke=\"currentColor\" "
        + "stroke-width=\"\(Int(width))\" stroke-linecap=\"round\">\(lines)</svg>\n"
}
try! svg(Mark.full, small: false).write(toFile: "\(brand)/mark.svg", atomically: true, encoding: .utf8)
try! svg(Mark.small, small: true).write(toFile: "\(brand)/mark-small.svg", atomically: true, encoding: .utf8)
