import Foundation

struct LayerConfig: Codable, Equatable {
    var shape: String            // "crystal" or "dot"
    var size: Double             // diameter in points
    var sizeVariation: Double    // 0...1, random +/- share of size
    var fallSpeed: Double        // points per second
    var speedVariation: Double   // 0...1
    var flakesPerSecond: Double  // per 1000 points of screen width
    var blur: Double             // blur radius in points (depth of field)
    var opacity: Double          // 0...1, multiplied with the global opacity
    var tumble: Double           // max spin in radians per second
    var windFactor: Double       // how strongly wind moves this layer (parallax)
}

struct Config: Codable, Equatable {
    var enabled = true
    var preset = "steady"        // "flurry", "steady" or "blizzard"
    var density = 1.0
    var speed = 1.0
    var size = 1.0
    var wind = 10.0              // points per second, positive blows right
    var gustStrength = 20.0
    var gustEverySeconds = [10.0, 30.0]
    var gustDurationSeconds = [3.0, 7.0]
    var opacity = 0.8
    var tint = "#E8F0FF"
    var tintVariation = 0.04
    var placement = "desktop"    // "desktop" (behind windows) or "above" (over everything)
    var pauseInLowPowerMode = true
    var respectReduceMotion = true
    var flakeImage = ""          // optional PNG path used for crystal layers
    var layers: [String: LayerConfig] = [
        "far": LayerConfig(shape: "dot", size: 5, sizeVariation: 0.5, fallSpeed: 35, speedVariation: 0.3,
                           flakesPerSecond: 5, blur: 0.5, opacity: 0.75, tumble: 0, windFactor: 0.5),
        "mid": LayerConfig(shape: "crystal", size: 11, sizeVariation: 0.4, fallSpeed: 70, speedVariation: 0.3,
                           flakesPerSecond: 5, blur: 0, opacity: 0.9, tumble: 0.6, windFactor: 1),
        "near": LayerConfig(shape: "crystal", size: 24, sizeVariation: 0.35, fallSpeed: 150, speedVariation: 0.25,
                            flakesPerSecond: 0.5, blur: 2.5, opacity: 0.85, tumble: 0.4, windFactor: 1.8),
    ]

    static let layerOrder = ["far", "mid", "near"]
    static let presets: [String: (density: Double, speed: Double, wind: Double)] = [
        "flurry": (0.4, 0.85, 0.6),
        "steady": (1, 1, 1),
        "blizzard": (2.2, 1.5, 3),
    ]

    var effective: (density: Double, speed: Double, wind: Double, gust: Double) {
        let p = Config.presets[preset] ?? (1, 1, 1)
        return (p.density * density, p.speed * speed, p.wind * wind, p.wind * gustStrength)
    }

    static func range(_ values: [Double]) -> ClosedRange<Double> {
        (values.min() ?? 0)...(values.max() ?? 0)
    }

    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/snowfall/config.json")

    /// Keys missing in the file fall back to the defaults, so old files keep working.
    static func decode(_ data: Data) throws -> Config {
        let defaults = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Config())) as! [String: Any]
        guard let user = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.propertyListReadCorrupt)
        }
        let merged = try JSONSerialization.data(withJSONObject: merge(defaults, user))
        return try JSONDecoder().decode(Config.self, from: merged)
    }

    static func merge(_ base: [String: Any], _ over: [String: Any]) -> [String: Any] {
        base.merging(over) { old, new in
            if let o = old as? [String: Any], let n = new as? [String: Any] { return merge(o, n) }
            return new
        }
    }

    static func load() -> Config? {
        guard let data = try? Data(contentsOf: url) else {
            write(Config())
            return Config()
        }
        do { return try decode(data) } catch {
            NSLog("Snowfall: config not loaded, keeping previous values: \(error)")
            return nil
        }
    }

    static func write(_ config: Config) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? encoder.encode(config).write(to: url, options: .atomic)
    }

    /// "#RRGGBB" to 0...1 components; white on bad input.
    static func rgb(_ hex: String) -> (r: Double, g: Double, b: Double) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return (1, 1, 1) }
        return (Double(v >> 16 & 0xFF) / 255, Double(v >> 8 & 0xFF) / 255, Double(v & 0xFF) / 255)
    }
}
