import CoreGraphics

/// The brand colours as 0xRRGGBB: the night behind the snow, the snow, and the light it catches.
/// Ember is lamplight deep enough for a light background or for white text on it.
enum Brand {
    static let night: UInt32 = 0x0D1730, snow: UInt32 = 0xE8F0FF, lamplight: UInt32 = 0xFFB454, ember: UInt32 = 0xCC7408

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
