import AppKit
import CoreImage
import QuartzCore

enum Flakes {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])

    /// Draws one white flake once; blur is baked in so rendering costs nothing per frame.
    static func image(shape: String, diameter: Double, blur: Double, scale: Double, custom: CGImage?) -> CGImage? {
        let pad = ceil(3 * blur * scale) + 2
        let side = Int(ceil(diameter * scale + 2 * pad))
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let r = CGFloat(diameter * scale / 2)
        ctx.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)

        if let custom {
            ctx.draw(custom, in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        } else if shape == "dot" {
            let colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.6), CGColor(gray: 1, alpha: 0)] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.5, 1])!
            ctx.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
        } else {
            let line = max(1, r * 0.14)
            let arm = r - line / 2
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
            ctx.setLineWidth(line)
            ctx.setLineCap(.round)
            for _ in 0..<6 {
                ctx.move(to: .zero)
                ctx.addLine(to: CGPoint(x: arm, y: 0))
                for (at, length) in [(0.45, 0.32), (0.72, 0.22)] {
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
        return ciContext.createCGImage(input.applyingGaussianBlur(sigma: blur * scale), from: input.extent)
    }
}

/// One transparent, click-through window per display with one emitter per depth layer.
final class Snowfield {
    let window: NSWindow
    private let screen: NSScreen
    private let container = CALayer()
    private var motion: [String: (layer: CAEmitterLayer, fall: Double, windFactor: Double)] = [:]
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
        container.frame = view.bounds
        view.layer!.addSublayer(container)
    }

    func apply(_ config: Config) {
        window.level = config.placement == "above"
            ? .screenSaver
            // Just under the desktop icons, so it also covers wallpaper apps.
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)

        container.sublayers?.forEach { $0.removeFromSuperlayer() }
        motion = [:]
        let (w, h) = (Double(container.bounds.width), Double(container.bounds.height))
        let scale = Double(screen.backingScaleFactor)
        let fx = config.effective
        let tint = Config.rgb(config.tint)
        let custom = config.flakeImage.isEmpty ? nil
            : NSImage(contentsOfFile: (config.flakeImage as NSString).expandingTildeInPath)?
                .cgImage(forProposedRect: nil, context: nil, hints: nil)
        let longestGust = config.gustDurationSeconds.max() ?? 0

        for name in Config.layerOrder {
            guard let l = config.layers[name] else { continue }
            let fall = max(1, l.fallSpeed * fx.speed)
            let size = max(1, l.size * config.size)
            let margin = size / 2 + 3 * l.blur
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
            let cell = CAEmitterCell()
            cell.name = name
            cell.contents = Flakes.image(shape: l.shape, diameter: size, blur: l.blur, scale: scale,
                                         custom: l.shape == "crystal" ? custom : nil)
            cell.contentsScale = CGFloat(scale)
            cell.birthRate = Float(l.flakesPerSecond * fx.density * width / 1000)
            cell.lifetime = Float(lifetime)
            cell.velocity = CGFloat(hypot(wind, fall))
            cell.velocityRange = CGFloat(fall * l.speedVariation)
            cell.emissionLongitude = CGFloat(Self.angle(wind: wind, fall: fall))
            cell.emissionRange = 0.12
            cell.scaleRange = CGFloat(l.sizeVariation)
            cell.spinRange = CGFloat(l.tumble)
            cell.color = CGColor(srgbRed: tint.r, green: tint.g, blue: tint.b, alpha: config.opacity * l.opacity)
            cell.redRange = Float(config.tintVariation)
            cell.greenRange = Float(config.tintVariation)
            cell.blueRange = Float(config.tintVariation)
            cell.alphaRange = Float(config.opacity * l.opacity * 0.3)
            emitter.emitterCells = [cell]

            container.addSublayer(emitter)
            motion[name] = (emitter, fall, l.windFactor)
        }
    }

    /// Emission angle 0 points straight down in this (unflipped) layer; positive angles lean right.
    private static func angle(wind: Double, fall: Double) -> Double { atan2(wind, fall) }

    /// Swells the wind and eases it back. Runs as one animation in the render server, so the app
    /// stays idle. It steers newly emitted flakes, so a gust travels down the screen.
    func gust(base: Double, extra: Double, duration: Double) {
        let steps = 16
        let envelope = (0...steps).map { pow(sin(.pi * Double($0) / Double(steps)), 2) }
        for (name, m) in motion {
            let winds = envelope.map { (base + extra * $0) * m.windFactor }
            for (key, values) in [("emissionLongitude", winds.map { Self.angle(wind: $0, fall: m.fall) }),
                                  ("velocity", winds.map { hypot($0, m.fall) })] {
                let animation = CAKeyframeAnimation(keyPath: "emitterCells.\(name).\(key)")
                animation.values = values
                animation.duration = duration
                m.layer.add(animation, forKey: "gust.\(key)")
            }
        }
    }

    /// Freezes the animation so the render server has nothing to draw.
    func setRunning(_ run: Bool) {
        guard run != running else { return }
        running = run
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if run {
            let pausedAt = container.timeOffset
            container.speed = 1
            container.timeOffset = 0
            container.beginTime = 0
            container.beginTime = container.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
        } else {
            let now = container.convertTime(CACurrentMediaTime(), from: nil)
            container.speed = 0
            container.timeOffset = now
        }
        CATransaction.commit()
    }
}
