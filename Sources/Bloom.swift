import CoreGraphics
import CoreImage
import Foundation

let softwareCI = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])

enum Bloom {
    /// The wallpaper scaling choices of System Settings that can be placed (tiling cannot).
    enum Scaling { case fill, fit, stretch, center }

    /// Where macOS draws a wallpaper of `image` pixels on a `screen` of that many points.
    static func frame(of image: CGSize, on screen: CGSize, _ scaling: Scaling, pixelsPerPoint: Double) -> CGRect {
        let (x, y) = (screen.width / image.width, screen.height / image.height)
        let scale: CGFloat
        switch scaling {
        case .fill: scale = max(x, y)
        case .fit: scale = min(x, y)
        case .stretch: return CGRect(origin: .zero, size: screen)
        case .center: scale = 1 / pixelsPerPoint
        }
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(
            x: (screen.width - size.width) / 2, y: (screen.height - size.height) / 2,
            width: size.width, height: size.height)
    }

    /// Finds the light sources of `image` (pixels whose strongest channel is above `threshold`,
    /// 0...1) and blurs them into a glow. `radius` is in pixels of `image`.
    ///
    /// Each connected light goes whole into one of `groups` pictures, neighbours into different
    /// ones, so the pictures can brighten and dim independently. Pictures without a light are
    /// left out. Each is premultiplied with alpha = strongest channel, so drawing it over the
    /// wallpaper brightens like a screen blend and leaves everything without a light untouched.
    ///
    /// A light must also stand out from its surroundings and be compact, so a bright sky, a pale
    /// rock or a white page does not glow, whatever the wallpaper.
    // ponytail: two rules of thumb tuned on renders of six wallpapers, not a real light
    // detector. "Stands out": brighter than the mean of the square around it (an eighth of the
    // picture wide) by `standsOut` (start, full weight). "Compact": at most `largestLight` of
    // the picture's area.
    static let standsOut = (from: 0.05, to: 0.2)
    static let largestLight = 0.005

    static func glows(of image: CGImage, threshold: Double, radius: Double, intensity: Double, groups: Int) -> [CGImage] {
        // The glow is blurry anyway, so it is computed small and scaled up by the layer.
        let shrink = min(1, 640 / Double(max(image.width, image.height)))
        let (w, h) = (max(1, Int(Double(image.width) * shrink)), max(1, Int(Double(image.height) * shrink)))
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let opaque = CGImageAlphaInfo.noneSkipLast.rawValue
        guard groups > 0,
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: srgb, bitmapInfo: opaque),
            let data = ctx.data
        else { return [] }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var lights = [UInt8](UnsafeBufferPointer(start: data.bindMemory(to: UInt8.self, capacity: w * h * 4), count: w * h * 4))

        for i in stride(from: 3, to: lights.count, by: 4) { lights[i] = 255 }
        let size = CGSize(width: w, height: h)

        // What surrounds each pixel: the mean brightness of the square around it, read from a
        // summed-area table (a Core Image blur this wide took half a second).
        let reach = max(w, h) / 16
        var sums = [Int](repeating: 0, count: (w + 1) * (h + 1))
        for y in 0..<h {
            var row = 0
            for x in 0..<w {
                let i = (y * w + x) * 4
                row += Int(max(lights[i], lights[i + 1], lights[i + 2]))
                sums[(y + 1) * (w + 1) + x + 1] = sums[y * (w + 1) + x + 1] + row
            }
        }

        // Keep only the lights; squaring the weight favours the clipped core over lit surroundings.
        let t = min(max(threshold, 0), 0.99)
        var lit = [Bool](repeating: false, count: w * h)
        for p in 0..<w * h {
            let i = p * 4
            let strongest = Double(max(lights[i], lights[i + 1], lights[i + 2])) / 255
            let (x0, x1) = (max(0, p % w - reach), min(w, p % w + reach + 1))
            let (y0, y1) = (max(0, p / w - reach), min(h, p / w + reach + 1))
            let sum = sums[y1 * (w + 1) + x1] - sums[y0 * (w + 1) + x1] - sums[y1 * (w + 1) + x0] + sums[y0 * (w + 1) + x0]
            let around = Double(sum) / Double((x1 - x0) * (y1 - y0)) / 255
            let contrast = min(1, max(0, (strongest - around - standsOut.from) / (standsOut.to - standsOut.from)))
            let weight = pow(max(0, (strongest - t) / (1 - t)), 2) * contrast
            for c in 0..<3 { lights[i + c] = UInt8(Double(lights[i + c]) * weight) }
            lit[p] = max(lights[i], lights[i + 1], lights[i + 2]) > 0
        }

        // Flood fill: touching lit pixels are one light; lights take the groups in turn. A lit
        // area larger than `largestLight` of the picture is sky or a bright surface: left out.
        let (none, tooLarge) = (-1, -2)
        var group = [Int](repeating: none, count: w * h)
        var found = 0
        var stack: [Int] = []
        for start in 0..<w * h where lit[start] && group[start] == none {
            let g = found % groups
            var members = [start]
            group[start] = g
            stack.append(start)
            while let p = stack.popLast() {
                let (x, y) = (p % w, p / w)
                for ny in max(0, y - 1)...min(h - 1, y + 1) {
                    for nx in max(0, x - 1)...min(w - 1, x + 1) {
                        let n = ny * w + nx
                        if lit[n] && group[n] == none {
                            group[n] = g
                            members.append(n)
                            stack.append(n)
                        }
                    }
                }
            }
            if Double(members.count) > largestLight * Double(w * h) {
                members.forEach { group[$0] = tooLarge }
            } else {
                found += 1
            }
        }

        let sigma = max(0.5, radius * shrink)
        return (0..<min(groups, found)).compactMap { g in
            var own = lights
            for p in 0..<w * h where group[p] != g {
                for c in 0..<3 { own[p * 4 + c] = 0 }
            }
            // A tight core plus a wide halo, blurred in linear light.
            let source = CIImage(bitmapData: Data(own), bytesPerRow: w * 4, size: size, format: .RGBA8, colorSpace: srgb)
            let wide = source.clampedToExtent().applyingGaussianBlur(sigma: sigma * 4)
            let glow = source.clampedToExtent().applyingGaussianBlur(sigma: sigma)
                .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: wide])
            softwareCI.render(glow, toBitmap: &own, rowBytes: w * 4, bounds: source.extent, format: .RGBA8, colorSpace: srgb)

            for i in stride(from: 0, to: own.count, by: 4) {
                var strongest: UInt8 = 0
                for c in 0..<3 {
                    own[i + c] = UInt8(min(255, Double(own[i + c]) * intensity))
                    strongest = max(strongest, own[i + c])
                }
                own[i + 3] = strongest
            }
            return CGDataProvider(data: Data(own) as CFData).flatMap {
                CGImage(
                    width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: srgb,
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                    provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            }
        }
    }
}
