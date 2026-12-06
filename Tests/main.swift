import CoreGraphics
import Foundation

// Partial file: missing keys and partial layers fall back to defaults.
let partial = #"{"wind": -5, "preset": "blizzard", "layers": {"near": {"blur": 9}}}"#.data(using: .utf8)!
let c = try Config.decode(partial)
assert(c.wind == -5)
assert(c.opacity == Config().opacity)
assert(c.layers["near"]?.blur == 9)
assert(c.layers["near"]?.size == Config().layers["near"]?.size)
assert(c.layers["far"] == Config().layers["far"])
assert(c.effective.density == 2.2 && c.effective.wind == -15)

// Full round trip.
let roundTrip = try Config.decode(JSONEncoder().encode(Config()))
assert(roundTrip == Config())

// Broken input throws instead of resetting the user's values.
assert((try? Config.decode("{nope".data(using: .utf8)!)) == nil)

// Depth planes: anchors kept, steps interpolated far to near; randomness 0 gives exact blends.
var exact = Config()
exact.randomness = 0
let planes = exact.planes()
assert(planes.count == 3 + 2 * exact.depthSteps)
assert(planes.first == exact.layers["far"] && planes.last == exact.layers["near"])
assert(planes[exact.depthSteps + 1] == exact.layers["mid"])
let far = exact.layers["far"]!, mid = exact.layers["mid"]!
assert(abs(planes[1].fallSpeed - (far.fallSpeed + (mid.fallSpeed - far.fallSpeed) / 3)) < 1e-9)
assert(zip(planes, planes.dropFirst()).allSatisfy { $0.fallSpeed < $1.fallSpeed })
exact.depthSteps = 0
assert(exact.planes().count == 3)

// Written JSON keeps short decimals and booleans.
let written = String(data: Config.json(["a": 0.3, "b": true, "c": [5.0]]), encoding: .utf8)!
assert(written.contains("0.3") && !written.contains("0.29") && written.contains("true") && !written.contains("5.0"))

// Tint parsing.
assert(Config.rgb("#FF8000") == (1, 128.0 / 255, 0))
assert(Config.rgb("garbage") == (1, 1, 1))

// Bloom: a white spot on dark grey glows around the spot only, and grey alone does not glow.
func picture(spot: Bool) -> CGImage {
    let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0.5, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
    if spot {
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 30, y: 30, width: 4, height: 4))
    }
    return ctx.makeImage()!
}
func alpha(_ image: CGImage, _ x: Int, _ y: Int) -> UInt8 {
    CFDataGetBytePtr(image.dataProvider!.data)![y * image.bytesPerRow + x * 4 + 3]
}
let lit = Bloom.glow(of: picture(spot: true), threshold: 0.8, radius: 1, intensity: 1)!
assert(alpha(lit, 32, 32) > 100)
assert(alpha(lit, 38, 32) > 0 && alpha(lit, 38, 32) < alpha(lit, 32, 32))
assert(alpha(lit, 2, 2) == 0)
let dark = Bloom.glow(of: picture(spot: false), threshold: 0.8, radius: 1, intensity: 1)!
assert((0..<64).allSatisfy { alpha(dark, $0, $0) == 0 })

print("config check ok")
