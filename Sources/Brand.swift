import CoreGraphics
import Foundation

/// The brand colours as 0xRRGGBB: the night behind the snow, the snow, and the light it catches.
/// Ember is lamplight deep enough for a light background or for white text on it.
enum Brand {
    static let night: UInt32 = 0x0D1730, snow: UInt32 = 0xE8F0FF, lamplight: UInt32 = 0xFFB454, ember: UInt32 = 0xCC7408
    static let dusk: UInt32 = 0x1B2748, frost: UInt32 = 0x9FB0D6

    static func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// The Firn crystal. Each of the six arms carries its branches on one side only, so every arm is an F.
enum Mark {
    typealias Branch = (at: CGFloat, length: CGFloat)
    static let full: [Branch] = [(0.4, 0.36), (0.7, 0.2)]
    /// One branch per arm, for sizes where two would run together.
    static let small: [Branch] = [(0.56, 0.36)]

    /// Stroke width that suits a crystal of this radius.
    static func lineWidth(radius: CGFloat, small: Bool = false) -> CGFloat { radius * (small ? 0.19 : 0.13) }

    /// Strokes around the origin with y pointing up and one arm pointing up.
    /// A branch leaves its arm to the right, parallel to the next arm.
    static func strokes(radius r: CGFloat, branches: [Branch] = full) -> [(from: CGPoint, to: CGPoint)] {
        (0..<6).flatMap { k -> [(from: CGPoint, to: CGPoint)] in
            let arm = CGFloat.pi / 2 - CGFloat(k) * .pi / 3
            let side = arm - .pi / 3
            func point(_ along: CGFloat, _ out: CGFloat = 0) -> CGPoint {
                CGPoint(x: r * (along * cos(arm) + out * cos(side)), y: r * (along * sin(arm) + out * sin(side)))
            }
            return [(point(0), point(1))] + branches.map { (point($0.at), point($0.at, $0.length)) }
        }
    }

    static func path(radius: CGFloat, branches: [Branch] = full) -> CGPath {
        let path = CGMutablePath()
        for stroke in strokes(radius: radius, branches: branches) {
            path.move(to: stroke.from)
            path.addLine(to: stroke.to)
        }
        return path
    }
}

/// The picture of the app icon and the social card: snow as a halftone on a hexagonal grid. Flakes are
/// small at the top and grow downwards until they pack into firn. A lamp lights the flake it stands on and
/// its six neighbours, and its light makes the flakes around them larger.
struct Halftone {
    struct Flake {
        let centre: CGPoint
        let radius: CGFloat
        let lit: Bool
    }

    let flakes: [Flake]
    /// The firn: solid below each flake that touches its neighbours, so no specks of night stay between them.
    let bank: CGPath

    /// `rect` with y pointing up, `spacing` from one flake to the next in a row, the lamp counted in rows from
    /// the top and columns from the left. `drift` lifts the bank in the middle, as a share of the height.
    init(in rect: CGRect, spacing s: CGFloat, lamp: (row: Int, column: Int), drift: CGFloat = 0) {
        let rowHeight = s * sqrt(3) / 2
        func centre(_ row: Int, _ column: Int) -> CGPoint {
            CGPoint(
                x: rect.minX + s / 2 + CGFloat(column) * s - (row % 2 == 0 ? 0 : s / 2),
                y: rect.maxY - rowHeight / 2 - CGFloat(row) * rowHeight)
        }
        let light = centre(lamp.row, lamp.column)
        let rows = Int((rect.height / rowHeight).rounded(.up))
        let columns = Int((rect.width / s).rounded(.up))
        let bank = CGMutablePath()
        flakes = (0...rows).flatMap { row in
            (0...columns).map { column in
                let p = centre(row, column)
                let across = (p.x - rect.minX) / rect.width
                let depth = min(1, max(0, (rect.maxY - p.y) / rect.height + drift * sin(.pi * (1.2 * across - 0.1))))
                let distance = hypot(p.x - light.x, p.y - light.y)
                let glow = 0.3 * exp(-pow(distance / (1.5 * s), 2))
                let radius = s * min(0.6, 0.07 + 0.55 * pow(depth, 2.2) + glow)
                if radius >= s / 2 {
                    bank.addRect(CGRect(x: p.x - s / 2, y: rect.minY - s, width: s, height: p.y - rect.minY + s))
                }
                return Flake(centre: p, radius: radius, lit: distance < 1.1 * s)
            }
        }
        self.bank = bank
    }

    /// The icon's picture on a square tile: fewer and larger flakes on small icons.
    static func tile(_ rect: CGRect, pixels: Int) -> Halftone {
        let (columns, lamp) = pixels >= 128 ? (11, (5, 3)) : pixels >= 48 ? (7, (3, 2)) : pixels >= 24 ? (5, (2, 1)) : (4, (1, 1))
        return Halftone(in: rect, spacing: rect.width / CGFloat(columns), lamp: lamp)
    }
}
