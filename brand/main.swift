// Draws the app icon and the mark. Run through ./build.sh, which passes the iconset and brand folders.
import AppKit
import SwiftUI

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func canvas(_ width: Int, _ height: Int) -> CGContext {
    CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func draw(_ halftone: Halftone, _ ctx: CGContext) {
    ctx.addPath(halftone.bank)
    ctx.setFillColor(Brand.color(Brand.snow))
    ctx.fillPath()
    for flake in halftone.flakes {
        let r = flake.radius
        ctx.setFillColor(Brand.color(flake.lit ? Brand.lamplight : Brand.snow))
        ctx.fillEllipse(in: CGRect(x: flake.centre.x - r, y: flake.centre.y - r, width: 2 * r, height: 2 * r))
    }
}

/// The icon on Apple's 1024 grid: an 824 tile with continuous corners, flat, without shadow or rim, because
/// macOS draws its own.
func icon(side: Int) -> CGImage {
    let ctx = canvas(side, side)
    ctx.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = RoundedRectangle(cornerRadius: 185.4, style: .continuous).path(in: rect).cgPath
    ctx.addPath(tile)
    ctx.setFillColor(Brand.color(Brand.night))
    ctx.fillPath()
    ctx.addPath(tile)
    ctx.clip()
    draw(Halftone.tile(rect, pixels: side), ctx)
    return ctx.makeImage()!
}

/// brand/wordmark.svg in Core Graphics: its viewBox has y pointing down, `origin` is its top left.
func wordmark(_ ctx: CGContext, origin: CGPoint, height: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: origin.x, y: origin.y)
    ctx.scaleBy(x: height / 114, y: -height / 114)
    ctx.translateBy(x: 2, y: 6)
    let letters = CGMutablePath()
    for (from, to) in [
        ((7, 0), (7, 100)), ((7, 0), (58, 0)), ((7, 48), (46, 48)), ((86, 36), (86, 100)),
        ((120, 36), (120, 100)), ((184, 36), (184, 100)),
    ] as [((CGFloat, CGFloat), (CGFloat, CGFloat))] {
        letters.move(to: CGPoint(x: from.0, y: from.1))
        letters.addLine(to: CGPoint(x: to.0, y: to.1))
    }
    letters.move(to: CGPoint(x: 120, y: 62))
    letters.addCurve(to: CGPoint(x: 151, y: 36), control1: CGPoint(x: 120, y: 46), control2: CGPoint(x: 132, y: 35))
    letters.move(to: CGPoint(x: 184, y: 64))
    letters.addCurve(to: CGPoint(x: 213, y: 35), control1: CGPoint(x: 184, y: 46), control2: CGPoint(x: 197, y: 35))
    letters.addCurve(to: CGPoint(x: 241, y: 64), control1: CGPoint(x: 229, y: 35), control2: CGPoint(x: 241, y: 46))
    letters.addLine(to: CGPoint(x: 241, y: 100))
    ctx.addPath(letters)
    ctx.setStrokeColor(Brand.color(Brand.snow))
    ctx.setLineWidth(13)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.setFillColor(Brand.color(Brand.lamplight))
    ctx.fillEllipse(in: CGRect(x: 77, y: -4, width: 18, height: 18))
    ctx.restoreGState()
}

/// The picture GitHub shows for a link to the repository: 1280 × 640, set by hand under Settings, General.
func social() -> CGImage {
    let (width, height) = (1280, 640)
    let ctx = canvas(width, height)
    ctx.setFillColor(Brand.color(Brand.night))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    draw(Halftone(in: CGRect(x: 0, y: 0, width: 1280, height: 250), spacing: 42, lamp: (row: 2, column: 23)), ctx)

    wordmark(ctx, origin: CGPoint(x: 80, y: 572), height: 56)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    let headline = NSAttributedString(
        string: "Snow on your desktop,\nlit by your wallpaper.",
        attributes: [
            .font: NSFont.systemFont(ofSize: 80, weight: .semibold),
            .foregroundColor: NSColor(cgColor: Brand.color(Brand.snow))!,
            .kern: -1,
        ])
    headline.draw(at: CGPoint(x: 74, y: 284))
    NSGraphicsContext.current = nil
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
write(social(), "\(brand)/social.png")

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
