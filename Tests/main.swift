import CoreGraphics
import Foundation

// Partial file: missing keys fall back to defaults, and the old name of "weather" still works.
let partial = #"{"wind": -5, "preset": "blizzard", "layers": {"near": {"blur": 9}}}"#.data(using: .utf8)!
let c = try Config.decode(partial)
assert(c.wind == -5)
assert(c.opacity == Config().opacity)
assert(c.weather == "blizzard" && c.effective.density == 2.2 && c.effective.wind == -15)
assert(try! Config.decode(#"{"preset": "flurry", "weather": "blizzard"}"#.data(using: .utf8)!).weather == "blizzard")

// Layers: a file with layers has exactly those, each completed from the default of its name or
// from "mid"; a file without has the three defaults. Far to near is small to large.
assert(c.layers.count == 1 && c.layers["near"]?.blur == 9)
assert(c.layers["near"]?.size == Config().layers["near"]?.size)
assert(try! Config.decode("{}".data(using: .utf8)!).layers == Config().layers)
let custom = try Config.decode(#"{"layers": {"far": {}, "haze": {"size": 2}, "huge": {"size": 80}}}"#.data(using: .utf8)!)
assert(custom.layerNames == ["haze", "far", "huge"])
assert(custom.layers["haze"]?.fallSpeed == Config().layers["mid"]?.fallSpeed)
assert(custom.planes().count == 3 + 2 * custom.depthSteps)
var grown = Config()
let added = grown.addLayer(like: "near")
assert(added == "layer 1" && grown.layers[added] == grown.layers["near"] && grown.layers.count == 4)
assert(grown.addLayer(like: "gone") == "layer 2" && grown.layers["layer 2"] == Config().layers["mid"])
var crowded = Config()
crowded.depthSteps = 100_000
assert(crowded.planes().count == 3 + 2 * 10)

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
assert(Config.hex(1, 128.0 / 255, 0) == "#FF8000" && Config.hex(2, -1, 0.5) == "#FF0080")

// A file is complete only when it lists every setting and nothing else.
let complete = try JSONEncoder().encode(Config())
assert(Config.lists(Config(), complete))
assert(!Config.lists(c, partial))
assert(!Config.lists(Config(), #"{"unknown": 1}"#.data(using: .utf8)!))
// What the app writes counts as complete, or it would rewrite the file forever.
var awkward = Config()
awkward.wind = 0.1 + 0.2
awkward.density = 1.0 / 3
let awkwardObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(awkward)) as! [String: Any]
assert(Config.lists(awkward, Config.json(awkwardObject)))

// Settings window controls: each sets several values, and putting a control where it already
// stands changes nothing.
var simple = Config()
simple.gusts = simple.gusts
simple.cursorPush = simple.cursorPush
simple.glow = simple.glow
simple.lights = simple.lights
simple.flakeStyle = simple.flakeStyle
assert(simple == Config())
simple.gusts = 1
assert(simple.gustStrength == 40 && simple.gustEverySeconds == [5, 15])
simple.gusts = 0
assert(simple.gustStrength == 0 && simple.gustEverySeconds == [20, 60])
simple.cursorPush = 3
assert(simple.cursorStrength == 3 && simple.cursorRadius == 150)
simple.glow = 2
assert(simple.bloom == 2 && simple.bloomTint == 1)
assert(simple.flakeStyle == "crystals")
_ = simple.addLayer(like: "far")
simple.flakeStyle = "dots"
assert(simple.flakeStyle == "dots" && simple.layers.values.allSatisfy { $0.shape == "dot" })
simple.flakeImage = "~/flake.png"
simple.flakeStyle = "picture"
assert(simple.flakeStyle == "picture" && simple.layers["near"]?.shape == "crystal")
simple.flakeStyle = "crystals"
assert(simple.flakeImage.isEmpty && simple.layers["far"]?.shape == "dot" && simple.layers["layer 1"]?.shape == "crystal")

// Presets: a preset carries the look and leaves the settings of this Mac alone; a look is
// recognised as its preset again; a partial preset fills up with defaults, not with the current look.
var mine = Config()
mine.enabled = false
mine.placement = "above"
var look = Config()
look.wind = 0.1 + 0.2
look.weather = "blizzard"
look.layers["haze"] = look.layers["far"]
let presetFile = look.preset()
let presetText = String(data: presetFile, encoding: .utf8)!
assert(Config.ownKeys.allSatisfy { !presetText.contains("\"\($0)\"") } && presetText.contains("madeWithVersion"))
let loaded = try mine.applying(preset: presetFile)
assert(!loaded.enabled && loaded.placement == "above")
assert(loaded.wind == look.wind && loaded.weather == "blizzard" && loaded.layers == look.layers)
assert(try! loaded.applying(preset: presetFile) == loaded && (try! mine.applying(preset: presetFile)) != mine)
let hostile = #"{"enabled": true, "placement": "desktop", "wind": 3}"#.data(using: .utf8)!
var breezy = mine
breezy.wind = 3
assert(try! loaded.applying(preset: hostile) == breezy)
assert((try? mine.applying(preset: "[1]".data(using: .utf8)!)) == nil)
assert((try? mine.applying(preset: #"{"wind": "strong"}"#.data(using: .utf8)!)) == nil)
assert(Config.presetName(" ../../Night: calm. ") == "-..-Night- calm" && Config.presetName(" .. ").isEmpty)
assert(Config.presetName("a/b") == "a-b")

// Bloom: each white spot on dark grey glows in a picture of its own, around that spot only,
// and grey alone does not glow.
func picture(spots: [Int], background: CGFloat = 0.5) -> CGImage {
    let ctx = CGContext(
        data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: background, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    for x in spots { ctx.fill(CGRect(x: x, y: 30, width: 4, height: 4)) }
    return ctx.makeImage()!
}
func alpha(_ image: CGImage, _ x: Int, _ y: Int) -> UInt8 {
    CFDataGetBytePtr(image.dataProvider!.data)![y * image.bytesPerRow + x * 4 + 3]
}
func glows(_ spots: [Int], groups: Int) -> [CGImage] {
    Bloom.glows(of: picture(spots: spots), threshold: 0.8, radius: 0.5, intensity: 1, groups: groups)
}
let lit = glows([6, 54], groups: 6)
assert(lit.count == 2)
assert(alpha(lit[0], 8, 32) > 100 && alpha(lit[0], 56, 32) == 0)
assert(alpha(lit[1], 56, 32) > 100 && alpha(lit[1], 8, 32) == 0)
assert(alpha(lit[0], 12, 32) > 0 && alpha(lit[0], 12, 32) < alpha(lit[0], 8, 32))
// More lights than groups: they share the pictures, none is dropped.
let shared = glows([6, 30, 54], groups: 2)
assert(shared.count == 2 && alpha(shared[0], 8, 32) > 100 && alpha(shared[0], 56, 32) > 100)
assert(glows([], groups: 6).isEmpty)

// Other wallpapers: a bright sky or a white page does not stand out from itself, and a wide
// white band is not compact, so none of them glows.
func lights(_ spots: [Int], on background: CGFloat) -> Int {
    Bloom.glows(of: picture(spots: spots, background: background), threshold: 0.8, radius: 0.5, intensity: 1, groups: 6).count
}
assert(lights([], on: 0.9) == 0)
assert(lights([], on: 1) == 0)
assert(lights([10, 14, 18, 22, 26, 30, 34], on: 0.2) == 0)
assert(lights([30], on: 0.2) == 1)

// Wallpaper placement for each scaling of System Settings: a 4K picture on a 1470 x 956 screen.
let (photo, display) = (CGSize(width: 3840, height: 2160), CGSize(width: 1470, height: 956))
func placed(_ scaling: Bloom.Scaling) -> [Int] {
    let f = Bloom.frame(of: photo, on: display, scaling, pixelsPerPoint: 2)
    return [f.minX, f.minY, f.width, f.height].map { Int($0.rounded()) }
}
assert(placed(.fill) == [-115, 0, 1700, 956])
assert(placed(.fit) == [0, 65, 1470, 827])
assert(placed(.stretch) == [0, 0, 1470, 956])
assert(placed(.center) == [-225, -62, 1920, 1080])

// The icon at every size: the lamp lights its flake and the six around it, and firn fills the bottom only.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
for pixels in [16, 32, 64, 1024] {
    let halftone = Halftone.tile(tile, pixels: pixels)
    assert(halftone.flakes.filter(\.lit).count == 7)
    assert(halftone.bank.contains(CGPoint(x: 512, y: 110)))
    assert(!halftone.bank.contains(CGPoint(x: 512, y: 700)))
}

print("config check ok")
