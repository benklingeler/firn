import CoreGraphics
import CoreImage

let softwareCI = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])

enum Bloom {
    /// Finds the light sources of `image` (pixels whose strongest channel is above `threshold`,
    /// 0...1) and blurs them into a glow. `radius` is in pixels of `image`.
    ///
    /// The result is premultiplied with alpha = strongest channel, so drawing it over the picture
    /// brightens like a screen blend and leaves everything without a light source untouched.
    // ponytail: a fixed brightness threshold, so a daytime picture glows across the whole sky.
    // Compare against a wide blur (local contrast) if that matters.
    static func glow(of image: CGImage, threshold: Double, radius: Double, intensity: Double) -> CGImage? {
        // The glow is blurry anyway, so it is computed small and scaled up by the layer.
        let shrink = min(1, 640 / Double(max(image.width, image.height)))
        let (w, h) = (max(1, Int(Double(image.width) * shrink)), max(1, Int(Double(image.height) * shrink)))
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        let count = w * h * 4

        // Keep only the lights; squaring the weight favours the clipped core over lit surroundings.
        let t = min(max(threshold, 0), 0.99)
        for i in stride(from: 0, to: count, by: 4) {
            let strongest = Double(max(pixels[i], pixels[i + 1], pixels[i + 2])) / 255
            let weight = pow(max(0, (strongest - t) / (1 - t)), 2)
            for c in 0..<3 { pixels[i + c] = UInt8(Double(pixels[i + c]) * weight) }
            pixels[i + 3] = 255
        }

        // A tight core plus a wide halo, blurred in linear light.
        guard let lights = ctx.makeImage() else { return nil }
        let source = CIImage(cgImage: lights)
        let sigma = max(0.5, radius * shrink)
        let wide = source.clampedToExtent().applyingGaussianBlur(sigma: sigma * 4)
        let glow = source.clampedToExtent().applyingGaussianBlur(sigma: sigma)
            .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: wide])
        softwareCI.render(glow, toBitmap: data, rowBytes: w * 4, bounds: source.extent, format: .RGBA8, colorSpace: srgb)

        for i in stride(from: 0, to: count, by: 4) {
            var strongest: UInt8 = 0
            for c in 0..<3 {
                pixels[i + c] = UInt8(min(255, Double(pixels[i + c]) * intensity))
                strongest = max(strongest, pixels[i + c])
            }
            pixels[i + 3] = strongest
        }
        return ctx.makeImage()
    }
}
