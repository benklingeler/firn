import AppKit
import CoreImage
import QuartzCore

enum Flakes {
    /// Draws one white flake once; blur is baked in so rendering costs nothing per frame.
    static func image(shape: String, diameter: Double, blur: Double, scale: Double, custom: CGImage?) -> CGImage? {
        let pad = ceil(3 * blur * scale) + 2
        let side = Int(ceil(diameter * scale + 2 * pad))
        guard
            let ctx = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let r = CGFloat(diameter * scale / 2)
        ctx.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)

        if let custom {
            ctx.draw(custom, in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        } else if shape == "dot" {
            let core = CGFloat.random(in: 0.35...0.8)
            let colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: core), CGColor(gray: 1, alpha: 0)] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.5, 1])!
            ctx.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
        } else {
            // Every call draws a different crystal: branch count, position and length vary.
            let line = max(1, r * CGFloat.random(in: 0.1...0.18))
            let arm = r - line / 2
            let branches = (0..<Int.random(in: 1...3)).map { _ in
                (CGFloat.random(in: 0.3...0.8), CGFloat.random(in: 0.15...0.4))
            }
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
            ctx.setLineWidth(line)
            ctx.setLineCap(.round)
            for _ in 0..<6 {
                ctx.move(to: .zero)
                ctx.addLine(to: CGPoint(x: arm, y: 0))
                for (at, length) in branches {
                    let base = CGPoint(x: arm * at, y: 0)
                    let dx = arm * length * 0.5, dy = arm * length * 0.866
                    ctx.move(to: base); ctx.addLine(to: CGPoint(x: base.x + dx, y: dy))
                    ctx.move(to: base); ctx.addLine(to: CGPoint(x: base.x + dx, y: -dy))
                }
                ctx.rotate(by: .pi / 3)
            }
            ctx.strokePath()
        }

        guard let sharp = ctx.makeImage() else { return nil }
        guard blur > 0 else { return sharp }
        let input = CIImage(cgImage: sharp)
        return softwareCI.createCGImage(input.applyingGaussianBlur(sigma: blur * scale), from: input.extent)
    }
}

/// One transparent, click-through window per display with one emitter per depth layer,
/// over a glow drawn from the wallpaper's light sources.
final class Snowfield {
    let window: NSWindow
    private let screen: NSScreen
    private let glow = CALayer()
    private let tint = CALayer()
    private var bloom = (strength: 0.0, threshold: 0.0, radius: 0.0, flicker: 0.0, tint: 0.0)
    private var glowKey = ""
    private let container = CALayer()
    private var motion: [(layer: CAEmitterLayer, cells: [String], fall: Double, windFactor: Double)] = []
    private(set) var running = true

    init(screen: NSScreen) {
        self.screen = screen
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        window.contentView = view
        // Snow, then the glow's colours drawn only where a flake is ("source atop": the window is
        // transparent, so the flakes are all there is below), then the glow itself on top.
        container.frame = view.bounds
        view.layer!.addSublayer(container)
        tint.frame = view.bounds
        tint.compositingFilter = CIFilter(name: "CISourceAtopCompositing")
        view.layer!.addSublayer(tint)
        glow.frame = view.bounds
        view.layer!.addSublayer(glow)
    }

    /// How System Settings scales this screen's wallpaper; "fill" when macOS does not say.
    private var wallpaperScaling: Bloom.Scaling {
        let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
        let clips = (options[.allowClipping] as? NSNumber)?.boolValue ?? true
        switch (options[.imageScaling] as? NSNumber).flatMap({ NSImageScaling(rawValue: $0.uintValue) }) {
        case .scaleAxesIndependently: return .stretch
        case .scaleNone: return .center
        default: return clips ? .fill : .fit
        }
    }

    /// Redraws the glow when the wallpaper (another file, the same file rewritten, another
    /// scaling) or the bloom settings changed.
    // ponytail: reads the wallpaper file macOS reports. Tiled, video and time-of-day wallpapers
    // do not match that file; capturing the desktop would, at the price of the Screen
    // Recording permission.
    func updateGlow() {
        let url = bloom.strength > 0 ? NSWorkspace.shared.desktopImageURL(for: screen) : nil
        let written = try? url?.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let scaling = wallpaperScaling
        let key = "\(url?.path ?? "") \(written?.timeIntervalSince1970 ?? 0) \(scaling) \(bloom)"
        guard key != glowKey else { return }
        glowKey = key
        let (bloom, bounds, pixelsPerPoint) = (bloom, glow.bounds.size, Double(screen.backingScaleFactor))
        // Reading and blurring the wallpaper can take a second, so it runs off the main thread;
        // the previous glow stays until the new one is ready.
        // ponytail: a calculation that is outdated by then still runs to the end and is dropped.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var (frame, glows, spills) = (CGRect.zero, [CGImage](), [CGImage]())
            if let wallpaper = url.flatMap({ NSImage(contentsOf: $0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) }) {
                frame = Bloom.frame(
                    of: CGSize(width: wallpaper.width, height: wallpaper.height), on: bounds,
                    scaling, pixelsPerPoint: pixelsPerPoint)
                // ponytail: 6 groups of lights, each one layer on its own rhythm. More groups make
                // neighbouring lights more independent at one more full-screen layer each.
                let radius = bloom.radius / (Double(frame.width) / Double(wallpaper.width))
                glows = Bloom.glows(
                    of: wallpaper, threshold: bloom.threshold, radius: radius,
                    intensity: bloom.strength, groups: 6)
                // The lights colour flakes well beyond their halo, so the tint uses a wider, stronger
                // spill. ponytail: 4x radius and 8x intensity, tuned on renders of a night wallpaper;
                // the lights group the same way, so spill and glow pair up by index and flicker together.
                if bloom.tint > 0 {
                    spills = Bloom.glows(
                        of: wallpaper, threshold: bloom.threshold, radius: radius * 4,
                        intensity: bloom.strength * 8, groups: 6)
                }
            } else if let url {
                NSLog("Firn: wallpaper not readable, no glow: \(url.path)")
            }
            DispatchQueue.main.async {
                guard let self, self.glowKey == key else { return }
                self.show(glows, spills: spills, in: frame)
            }
        }
    }

    private func show(_ glows: [CGImage], spills: [CGImage], in frame: CGRect) {
        glow.sublayers?.forEach { $0.removeFromSuperlayer() }
        tint.sublayers?.forEach { $0.removeFromSuperlayer() }
        tint.opacity = Float(min(max(bloom.tint, 0), 1))
        for (index, image) in glows.enumerated() {
            let layer = CALayer()
            layer.frame = frame
            layer.contents = image
            let tinted = CALayer()
            tinted.frame = frame
            tinted.contents = index < spills.count ? spills[index] : nil
            tint.addSublayer(tinted)
            if bloom.flicker > 0 {
                // Runs in the render server like the snow, so the app stays idle.
                let levels = (0..<8).map { _ in 1 - min(1, bloom.flicker) * Double.random(in: 0...1) }
                let flicker = CAKeyframeAnimation(keyPath: "opacity")
                flicker.values = levels + [levels[0]]
                flicker.calculationMode = .cubic
                flicker.duration = Double.random(in: 7...13)
                flicker.repeatCount = .infinity
                layer.add(flicker, forKey: "flicker")
                tinted.add(flicker, forKey: "flicker")
            }
            glow.addSublayer(layer)
        }
    }

    func apply(_ config: Config) {
        window.level =
            config.placement == "above"
            ? .screenSaver
            // Just under the desktop icons, so it also covers wallpaper apps.
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)

        bloom = (config.bloom, config.bloomThreshold, config.bloomRadius, config.bloomFlicker, config.bloomTint)
        updateGlow()

        container.sublayers?.forEach { $0.removeFromSuperlayer() }
        motion = []
        cursor = nil
        let (w, h) = (Double(container.bounds.width), Double(container.bounds.height))
        let scale = Double(screen.backingScaleFactor)
        let fx = config.effective
        let tint = Config.rgb(config.tint)
        let custom =
            config.flakeImage.isEmpty
            ? nil
            : NSImage(contentsOfFile: (config.flakeImage as NSString).expandingTildeInPath)?
                .cgImage(forProposedRect: nil, context: nil, hints: nil)
        let longestGust = config.gustDurationSeconds.max() ?? 0

        let r = max(0, config.randomness)
        for (index, plane) in config.planes().enumerated() {
            var l = plane
            l.blur *= max(0, config.blur)
            let fall = max(1, l.fallSpeed * fx.speed)
            let size = max(1, l.size * config.size)
            let margin = size * (1 + l.sizeVariation) / 2 + 3 * (l.blur * (1 + r) + r)
            let slowest = fall * (1 - min(max(l.speedVariation, 0), 0.9))
            let lifetime = (h + 2 * margin) / slowest * 1.05

            // Flakes start upwind off-screen so wind never leaves an empty strip.
            let drift = (abs(fx.wind) * lifetime + fx.gust * longestGust) * l.windFactor
            let spread = h * 0.12
            let left = (fx.wind >= 0 ? drift : 0) + spread
            let right = (fx.wind < 0 ? drift : 0) + spread
            let width = w + left + right

            let emitter = CAEmitterLayer()
            emitter.frame = container.bounds
            emitter.emitterShape = .line
            emitter.emitterPosition = CGPoint(x: (w + right - left) / 2, y: h + margin)
            emitter.emitterSize = CGSize(width: width, height: 0)
            emitter.seed = UInt32.random(in: 0...UInt32.max)
            // Start in the past so the screen is already full instead of filling from the top.
            emitter.beginTime = container.convertTime(CACurrentMediaTime(), from: nil) - lifetime

            let wind = fx.wind * l.windFactor
            let alpha = config.opacity * l.opacity
            let tv = config.tintVariation
            // ponytail: 3 designs per plane; more adds variety but also one emitter cell each.
            emitter.emitterCells = (0..<3).map { variant in
                let cell = CAEmitterCell()
                cell.name = "p\(index)v\(variant)"
                cell.contents = Flakes.image(
                    shape: l.shape,
                    diameter: max(1, size * Double.random(in: (1 - 0.15 * r)...(1 + 0.15 * r))),
                    blur: max(0, l.blur * Double.random(in: (1 - 0.5 * r)...(1 + 0.5 * r)) + Double.random(in: 0...0.4) * r),
                    scale: scale,
                    custom: l.shape == "crystal" ? custom : nil)
                cell.contentsScale = CGFloat(scale)
                // ponytail: capped at 100 times a default layer in a blizzard, so a config or preset
                // from elsewhere cannot flood the screen.
                cell.birthRate = Float(min(2000, l.flakesPerSecond * fx.density * width / 1000 / 3))
                cell.lifetime = Float(lifetime)
                cell.velocity = CGFloat(hypot(wind, fall))
                cell.velocityRange = CGFloat(fall * l.speedVariation)
                cell.emissionLongitude = CGFloat(Self.angle(wind: wind, fall: fall))
                cell.emissionRange = 0.12
                cell.scaleRange = CGFloat(l.sizeVariation)
                cell.spinRange = CGFloat(l.tumble)
                func channel(_ c: Double) -> Double { min(1, max(0, c + Double.random(in: -tv...tv) / 2)) }
                cell.color = CGColor(srgbRed: channel(tint.r), green: channel(tint.g), blue: channel(tint.b), alpha: alpha)
                cell.redRange = Float(tv)
                cell.greenRange = Float(tv)
                cell.blueRange = Float(tv)
                cell.alphaRange = Float(alpha * 0.45)
                return cell
            }

            if config.cursorStrength > 0,
                let repeller = Self.repeller(strength: config.cursorStrength * l.windFactor, radius: config.cursorRadius)
            {
                emitter.setValue([repeller], forKey: "emitterBehaviors")
            }

            container.addSublayer(emitter)
            motion.append((emitter, emitter.emitterCells!.compactMap(\.name), fall, l.windFactor))
        }
    }

    // ponytail: private Core Animation API (CAEmitterBehavior). It runs in the render server, so
    // existing flakes react without per-frame work here. Returns nil, and the cursor effect is
    // simply off, if a macOS update removes it.
    private static func repeller(strength: Double, radius: Double) -> NSObject? {
        let selector = NSSelectorFromString("behaviorWithType:")
        guard let type = NSClassFromString("CAEmitterBehavior") as AnyObject?,
            type.responds(to: selector),
            let behavior = type.perform(selector, with: "attractor")?.takeUnretainedValue() as? NSObject
        else { return nil }
        behavior.setValue("cursor", forKey: "name")
        behavior.setValue(false, forKey: "enabled")
        // Pushed flakes keep their sideways speed, so the strength also sets how wide the wake
        // below the cursor gets; radius and falloff did not narrow it in render tests.
        behavior.setValue(-0.5 * strength, forKey: "stiffness")
        behavior.setValue(radius, forKey: "radius")
        // Without a falloff the force reaches every flake on screen and flings them all away.
        // ponytail: -290 measured to keep the push local (render test); not documented by Apple.
        behavior.setValue(-290, forKey: "falloff")
        return behavior
    }

    private var cursor: CGPoint?

    /// Moves the repelling point; `global` is in screen coordinates. Off this display it is
    /// switched off, because even a distant point still pushes the whole field a little.
    func setCursor(_ global: NSPoint) {
        let frame = window.frame
        let local = frame.contains(global) ? CGPoint(x: global.x - frame.minX, y: global.y - frame.minY) : nil
        guard local != cursor else { return }
        let toggled = (local == nil) != (cursor == nil)
        cursor = local
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for m in motion {
            if let local { m.layer.setValue(NSValue(point: local), forKeyPath: "emitterBehaviors.cursor.position") }
            if toggled { m.layer.setValue(local != nil, forKeyPath: "emitterBehaviors.cursor.enabled") }
        }
        CATransaction.commit()
    }

    /// Emission angle 0 points straight down in this (unflipped) layer; positive angles lean right.
    private static func angle(wind: Double, fall: Double) -> Double { atan2(wind, fall) }

    /// Swells the wind and eases it back. Runs as one animation in the render server, so the app
    /// stays idle. It steers newly emitted flakes, so a gust travels down the screen.
    func gust(base: Double, extra: Double, duration: Double) {
        let steps = 16
        let envelope = (0...steps).map { pow(sin(.pi * Double($0) / Double(steps)), 2) }
        for m in motion {
            let winds = envelope.map { (base + extra * $0) * m.windFactor }
            for (key, values) in [
                ("emissionLongitude", winds.map { Self.angle(wind: $0, fall: m.fall) }),
                ("velocity", winds.map { hypot($0, m.fall) }),
            ] {
                for name in m.cells {
                    let animation = CAKeyframeAnimation(keyPath: "emitterCells.\(name).\(key)")
                    animation.values = values
                    animation.duration = duration
                    m.layer.add(animation, forKey: "gust.\(name).\(key)")
                }
            }
        }
    }

    /// Freezes the animation so the render server has nothing to draw.
    func setRunning(_ run: Bool) {
        guard run != running else { return }
        running = run
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [glow, container] {
            if run {
                let pausedAt = layer.timeOffset
                layer.speed = 1
                layer.timeOffset = 0
                layer.beginTime = 0
                layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
            } else {
                let now = layer.convertTime(CACurrentMediaTime(), from: nil)
                layer.speed = 0
                layer.timeOffset = now
            }
        }
        CATransaction.commit()
    }
}
