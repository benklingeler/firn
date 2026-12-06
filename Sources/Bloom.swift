import CoreGraphics
import CoreImage
import Foundation

let softwareCI = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])

enum Bloom {
    /// Finds the light sources of `image` (pixels whose strongest channel is above `threshold`,
    /// 0...1) and blurs them into a glow. `radius` is in pixels of `image`.
    ///
    /// Each connected light goes whole into one of `groups` pictures, neighbours into different
    /// ones, so the pictures can brighten and dim independently. Pictures without a light are
    /// left out. Each is premultiplied with alpha = strongest channel, so drawing it over the
    /// wallpaper brightens like a screen blend and leaves everything without a light untouched.
    // ponytail: a fixed brightness threshold, so a daytime picture glows across the whole sky.
    // Compare against a wide blur (local contrast) if that matters.
    static func glows(of image: CGImage, threshold: Double, radius: Double, intensity: Double, groups: Int) -> [CGImage] {
        // The glow is blurry anyway, so it is computed small and scaled up by the layer.
        let shrink = min(1, 640 / Double(max(image.width, image.height)))
        let (w, h) = (max(1, Int(Double(image.width) * shrink)), max(1, Int(Double(image.height) * shrink)))
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let opaque = CGImageAlphaInfo.noneSkipLast.rawValue
        guard groups > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: srgb, bitmapInfo: opaque),
              let data = ctx.data else { return [] }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var lights = [UInt8](UnsafeBufferPointer(start: data.bindMemory(to: UInt8.self, capacity: w * h * 4), count: w * h * 4))

        // Keep only the lights; squaring the weight favours the clipped core over lit surroundings.
        let t = min(max(threshold, 0), 0.99)
        var lit = [Bool](repeating: false, count: w * h)
        for p in 0..<w * h {
            let i = p * 4
            let strongest = Double(max(lights[i], lights[i + 1], lights[i + 2])) / 255
            let weight = pow(max(0, (strongest - t) / (1 - t)), 2)
            for c in 0..<3 { lights[i + c] = UInt8(Double(lights[i + c]) * weight) }
            lights[i + 3] = 255
            lit[p] = max(lights[i], lights[i + 1], lights[i + 2]) > 0
        }

        // Flood fill: touching lit pixels are one light; lights take the groups in turn.
        let none = -1
        var group = [Int](repeating: none, count: w * h)
        var found = 0
        var stack: [Int] = []
        for start in 0..<w * h where lit[start] && group[start] == none {
            let g = found % groups
            found += 1
            group[start] = g
            stack.append(start)
            while let p = stack.popLast() {
                let (x, y) = (p % w, p / w)
                for ny in max(0, y - 1)...min(h - 1, y + 1) {
                    for nx in max(0, x - 1)...min(w - 1, x + 1) {
                        let n = ny * w + nx
                        if lit[n] && group[n] == none {
                            group[n] = g
                            stack.append(n)
                        }
                    }
                }
            }
        }

        let sigma = max(0.5, radius * shrink)
        let size = CGSize(width: w, height: h)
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
                CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: srgb,
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                        provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            }
        }
    }
}
