// Renders the README media without the Screen Recording permission: this process opens Firn's
// own snow window and captures it over a night scene drawn here (a process may always capture
// its own windows).
//
//   swiftc -swift-version 5 -target arm64-apple-macos14 \
//     Sources/{Config,Bloom,Snow,Brand,Settings}.swift demo/main.swift -o build/demo
//   build/demo video docs/media/firn.mp4 [seconds]      needs ffmpeg
//   build/demo still docs/media/blizzard.png [weather]
//   build/demo settings docs/media/settings.png
import AppKit
import SwiftUI

let args = CommandLine.arguments
guard args.count >= 3, ["video", "still", "settings"].contains(args[1]) else {
    print("usage: demo video <out.mp4> [seconds] | still <out.png> [weather] | settings <out.png>")
    exit(2)
}
let (mode, out) = (args[1], URL(fileURLWithPath: args[2]))
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func capture(_ window: NSWindow, _ options: CGWindowImageOption) -> CGImage {
    guard let image = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(window.windowNumber), options)
    else { fatalError("window not captured") }
    return image
}

func writePNG(_ image: CGImage) {
    try! FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: out)
    print("wrote \(out.path) \(image.width)x\(image.height)")
}

func after(_ seconds: Double, _ work: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
}

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

/// A snowy hillside at night in the brand colours, with a moon, a cabin and lamps as light sources.
func nightScene(_ size: CGSize, scale: CGFloat) -> CGImage {
    let ctx = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    let (w, h, u) = (size.width, size.height, size.height / 956)
    var random = Seeded(state: 7)
    let (trees, farTrees, snow, farSnow, horizon): (UInt32, UInt32, UInt32, UInt32, UInt32) = (
        0x091122, 0x101C3B, 0x34497F, 0x273A6C, 0x22376B
    )
    func fill(_ hex: UInt32, _ alpha: CGFloat = 1) { ctx.setFillColor(Brand.color(hex, alpha: alpha)) }
    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    func ridge(_ base: CGFloat, _ height: CGFloat, _ phase: CGFloat) -> (CGFloat) -> CGFloat {
        { x in base + height * (sin(x / w * 5 + phase) + 0.5 * sin(x / w * 13 + 2 * phase)) }
    }
    func ground(_ y: (CGFloat) -> CGFloat) {
        ctx.move(to: .zero)
        for x in stride(from: 0, through: w + 8, by: 8) { ctx.addLine(to: CGPoint(x: x, y: y(x))) }
        ctx.addLine(to: CGPoint(x: w + 8, y: 0))
        ctx.fillPath()
    }
    func pine(_ x: CGFloat, _ y: CGFloat, _ t: CGFloat) {
        ctx.fill(CGRect(x: x - t * 0.03, y: y, width: t * 0.06, height: t * 0.15))
        for tier in 0..<3 {
            let (k, half) = (CGFloat(tier), t * (0.26 - 0.06 * CGFloat(tier)))
            ctx.move(to: CGPoint(x: x - half, y: y + t * (0.12 + 0.22 * k)))
            ctx.addLine(to: CGPoint(x: x + half, y: y + t * (0.12 + 0.22 * k)))
            ctx.addLine(to: CGPoint(x: x, y: y + t * (0.55 + 0.225 * k)))
            ctx.fillPath()
        }
    }

    let sky = CGGradient(colorsSpace: srgb, colors: [Brand.color(horizon), Brand.color(Brand.night)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: h * 0.3), end: CGPoint(x: 0, y: h), options: [.drawsBeforeStartLocation])
    for _ in 0..<70 {
        fill(Brand.snow, .random(in: 0.3...0.85, using: &random))
        disc(.random(in: 0...w, using: &random), .random(in: h * 0.45...h, using: &random), .random(in: 0.6...1.5, using: &random) * u)
    }
    fill(Brand.snow)
    disc(w * 0.8, h * 0.78, 40 * u)

    let far = ridge(h * 0.36, h * 0.045, 1)
    fill(farSnow)
    ground(far)
    fill(farTrees)
    for _ in 0..<30 {
        let x = CGFloat.random(in: 0...w, using: &random)
        pine(x, far(x) - 3 * u, .random(in: 40...85, using: &random) * u)
    }

    let near = ridge(h * 0.2, h * 0.028, 4)
    fill(snow)
    ground(near)

    let cabin = CGRect(x: w * 0.2, y: near(w * 0.26) - 6 * u, width: 176 * u, height: 84 * u)
    fill(trees)
    ctx.fill(cabin)
    ctx.fill(CGRect(x: cabin.maxX - 46 * u, y: cabin.maxY, width: 18 * u, height: 58 * u))
    fill(0x8496C0)
    ctx.move(to: CGPoint(x: cabin.minX - 16 * u, y: cabin.maxY))
    ctx.addLine(to: CGPoint(x: cabin.maxX + 16 * u, y: cabin.maxY))
    ctx.addLine(to: CGPoint(x: cabin.midX, y: cabin.maxY + 58 * u))
    ctx.fillPath()
    for x in [cabin.minX + 26 * u, cabin.maxX - 54 * u] {
        let window = CGRect(x: x, y: cabin.minY + 30 * u, width: 28 * u, height: 32 * u)
        fill(Brand.lamplight)
        ctx.fill(window)
        fill(trees)
        ctx.fill(CGRect(x: window.midX - u, y: window.minY, width: 2 * u, height: window.height))
        ctx.fill(CGRect(x: window.minX, y: window.midY - u, width: window.width, height: 2 * u))
    }

    for position in [0.5, 0.64, 0.78, 0.92] {
        let (x, y) = (w * position, near(w * position))
        fill(trees)
        ctx.fill(CGRect(x: x - 1.5 * u, y: y - 4 * u, width: 3 * u, height: 78 * u))
        fill(Brand.lamplight)
        disc(x, y + 76 * u, 6 * u)
    }
    fill(trees)
    for (position, height) in [(0.04, 200.0), (0.1, 150), (0.42, 220), (0.57, 130), (0.71, 180), (0.85, 240), (0.97, 170)] {
        pine(w * position, near(w * position) - 8 * u, height * u)
    }
    return ctx.makeImage()!
}

/// Mirrors Snowfield.show, which reads only the desktop wallpaper: the same glow and flake tint,
/// computed from the drawn scene instead.
func light(_ field: Snowfield, from scene: CGImage, _ config: Config) {
    let layers = field.window.contentView!.layer!.sublayers!
    precondition(layers.count == 3, "Snowfield no longer stacks snow, tint, glow")
    let (tint, glow) = (layers[1], layers[2])
    let radius = config.bloomRadius * Double(scene.width) / Double(glow.bounds.width)
    let glows = Bloom.glows(of: scene, threshold: config.bloomThreshold, radius: radius, intensity: config.bloom, groups: 6)
    let spills = Bloom.glows(of: scene, threshold: config.bloomThreshold, radius: radius * 4, intensity: config.bloom * 8, groups: 6)
    tint.opacity = Float(config.bloomTint)
    for (index, image) in glows.enumerated() {
        let levels = (0..<8).map { _ in 1 - min(1, config.bloomFlicker) * Double.random(in: 0...1) }
        let flicker = CAKeyframeAnimation(keyPath: "opacity")
        flicker.values = levels + [levels[0]]
        flicker.calculationMode = .cubic
        flicker.duration = Double.random(in: 7...13)
        flicker.repeatCount = .infinity
        for (parent, contents) in [(glow, image), (tint, index < spills.count ? spills[index] : nil)] {
            let layer = CALayer()
            layer.frame = glow.bounds
            layer.contents = contents
            layer.add(flicker, forKey: "flicker")
            parent.addSublayer(layer)
        }
    }
}

/// A bitmap of the scene with the snow window drawn over it, as the desktop would show them.
func canvas(width: Int, height: Int) -> CGContext {
    CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: srgb,
        bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)!
}

var keep: [Any] = []

if mode == "settings" {
    let model = SettingsModel(config: Config()) { _ in }
    let content = NSHostingController(rootView: SettingsView(model: model).tint(Color(cgColor: Brand.color(Brand.lamplight))))
    content.sizingOptions = [.preferredContentSize]
    let window = NSWindow(contentViewController: content)
    window.title = "Firn Settings"
    window.styleMask = [.titled, .closable]
    window.appearance = NSAppearance(named: .darkAqua)
    window.center()
    keep = [model, window]
    app.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    after(1) {
        writePNG(capture(window, [.bestResolution]))
        exit(0)
    }
} else {
    // The smallest screen: flakes are sized in points, so they stay visible in a README-sized picture.
    let screen = NSScreen.screens.min { $0.frame.width < $1.frame.width }!
    var config = Config()
    if mode == "still", args.count > 3 { config.weather = args[3] }
    let scene = nightScene(screen.frame.size, scale: 2)
    let field = Snowfield(screen: screen)
    var unlit = config
    unlit.bloom = 0
    field.apply(unlit)
    field.window.orderFrontRegardless()
    keep = [field]
    // The field clears its glow once it has applied the config, and a new glow takes a moment to show.
    func whenLit(_ work: @escaping () -> Void) {
        after(0.6) {
            light(field, from: scene, config)
            after(1.5, work)
        }
    }

    if mode == "still" {
        whenLit {
            let snow = capture(field.window, [.boundsIgnoreFraming, .bestResolution])
            let ctx = canvas(width: snow.width, height: snow.height)
            let all = CGRect(x: 0, y: 0, width: snow.width, height: snow.height)
            ctx.draw(scene, in: all)
            ctx.draw(snow, in: all)
            writePNG(ctx.makeImage()!)
            exit(0)
        }
    } else {
        let (seconds, fps) = (args.count > 3 ? Double(args[3]) ?? 8 : 8, 30.0)
        let width = 1280
        let height = Int((Double(width) * screen.frame.height / screen.frame.width / 2).rounded()) * 2
        let ctx = canvas(width: width, height: height)
        let all = CGRect(x: 0, y: 0, width: width, height: height)
        ctx.interpolationQuality = .high
        ctx.draw(scene, in: all)
        let backdrop = ctx.makeImage()!
        ctx.interpolationQuality = .medium

        try! FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        let (ffmpeg, pipe) = (Process(), Pipe())
        ffmpeg.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        ffmpeg.arguments = [
            "ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "bgr0",
            "-s", "\(width)x\(height)", "-r", "\(Int(fps))", "-i", "-",
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-movflags", "+faststart", out.path,
        ]
        ffmpeg.standardInput = pipe
        try! ffmpeg.run()

        whenLit {
            let fx = config.effective
            after(1) { field.gust(base: fx.wind, extra: fx.gust, duration: 5) }
            let (start, total) = (CACurrentMediaTime(), Int(seconds * fps))
            var (written, captured) = (0, 0)
            Timer.scheduledTimer(withTimeInterval: 1 / fps, repeats: true) { timer in
                ctx.draw(backdrop, in: all)
                ctx.draw(capture(field.window, [.boundsIgnoreFraming, .nominalResolution]), in: all)
                captured += 1
                // A late capture is written twice, so the video keeps real-time speed.
                let due = min(total, Int((CACurrentMediaTime() - start) * fps) + 1)
                while written < due {
                    pipe.fileHandleForWriting.write(Data(bytesNoCopy: ctx.data!, count: width * height * 4, deallocator: .none))
                    written += 1
                }
                guard written == total else { return }
                timer.invalidate()
                try? pipe.fileHandleForWriting.close()
                ffmpeg.waitUntilExit()
                print("wrote \(out.path) \(width)x\(height), \(captured) captures for \(total) frames")
                exit(ffmpeg.terminationStatus)
            }
        }
    }
}
app.run()
