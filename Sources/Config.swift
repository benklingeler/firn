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

    /// A depth plane between self (t = 0) and other (t = 1), each value nudged at random.
    func blend(_ other: LayerConfig, _ t: Double, randomness r: Double) -> LayerConfig {
        func mix(_ a: Double, _ b: Double, _ spread: Double) -> Double {
            max(0, (a + (b - a) * t) * (1 + Double.random(in: -spread...spread) * r))
        }
        return LayerConfig(
            shape: Double.random(in: 0..<1) < t ? other.shape : shape,
            size: mix(size, other.size, 0.2),
            sizeVariation: mix(sizeVariation, other.sizeVariation, 0),
            fallSpeed: mix(fallSpeed, other.fallSpeed, 0.12),
            speedVariation: mix(speedVariation, other.speedVariation, 0),
            flakesPerSecond: mix(flakesPerSecond, other.flakesPerSecond, 0.2),
            blur: mix(blur, other.blur, 0.4),
            opacity: min(1, mix(opacity, other.opacity, 0.15)),
            tumble: mix(tumble, other.tumble, 0.3),
            windFactor: mix(windFactor, other.windFactor, 0.1))
    }
}

struct Config: Codable, Equatable {
    var enabled = true
    var weather = "steady"       // "flurry", "steady" or "blizzard"
    var density = 1.0
    var speed = 1.0
    var size = 1.0
    var blur = 1.0               // multiplies the blur of every layer
    var wind = 10.0              // points per second, positive blows right
    var gustStrength = 20.0
    var gustEverySeconds = [10.0, 30.0]
    var gustDurationSeconds = [3.0, 7.0]
    var opacity = 0.8
    var tint = "#E8F0FF"
    var tintVariation = 0.1
    var depthSteps = 2           // extra depth planes between far/mid and mid/near
    var randomness = 1.0         // 0 = exact values, 2 = twice the random spread
    var cursorStrength = 1.0     // how hard flakes swerve away from the cursor, 0 = off
    var cursorRadius = 90.0      // points
    var bloom = 0.8              // glow around the wallpaper's light sources, 0 = off
    var bloomThreshold = 0.8     // 0...1, how bright a pixel must be to count as a light
    var bloomRadius = 12.0       // points; the outer halo is four times as wide
    var bloomFlicker = 0.6       // 0...1, how far each light dims on its own rhythm, 0 = steady
    var bloomTint = 0.5          // 0...1, how much the lights colour the flakes passing them
    var placement = "desktop"    // "desktop" (behind windows) or "above" (over everything)
    var pauseInLowPowerMode = true
    var respectReduceMotion = true
    var flakeImage = ""          // optional PNG path used for crystal layers
    // Any number of layers under any names; the three below are only the defaults.
    var layers: [String: LayerConfig] = [
        "far": LayerConfig(shape: "dot", size: 5, sizeVariation: 0.6, fallSpeed: 35, speedVariation: 0.35,
                           flakesPerSecond: 8, blur: 0.6, opacity: 0.75, tumble: 0, windFactor: 0.5),
        "mid": LayerConfig(shape: "crystal", size: 11, sizeVariation: 0.5, fallSpeed: 70, speedVariation: 0.3,
                           flakesPerSecond: 6, blur: 0, opacity: 0.9, tumble: 0.6, windFactor: 1),
        "near": LayerConfig(shape: "crystal", size: 24, sizeVariation: 0.45, fallSpeed: 150, speedVariation: 0.25,
                            flakesPerSecond: 0.8, blur: 2.5, opacity: 0.85, tumble: 0.4, windFactor: 1.8),
    ]

    /// Far to near: the configured layers plus `depthSteps` randomized planes between each pair.
    func planes() -> [LayerConfig] {
        let anchors = layerNames.compactMap { layers[$0] }
        guard let first = anchors.first else { return [] }
        // ponytail: at most 10 steps, so a config from elsewhere cannot ask for thousands of planes.
        let steps = min(max(0, depthSteps), 10)
        var result = [first]
        for (a, b) in zip(anchors, anchors.dropFirst()) {
            for i in 1...steps + 1 {
                result.append(i == steps + 1 ? b : a.blend(b, Double(i) / Double(steps + 1), randomness: randomness))
            }
        }
        return result
    }

    /// The layers from far to near.
    // ponytail: the order is the flake size (bigger is nearer), so layers need no position of
    // their own. Add an explicit order when a small-flake layer has to sit in front.
    var layerNames: [String] {
        layers.keys.sorted { (layers[$0]!.size, $0) < (layers[$1]!.size, $1) }
    }

    static let weatherOrder = ["flurry", "steady", "blizzard"]
    static let weathers: [String: (density: Double, speed: Double, wind: Double)] = [
        "flurry": (0.4, 0.85, 0.6),
        "steady": (1, 1, 1),
        "blizzard": (2.2, 1.5, 3),
    ]

    var effective: (density: Double, speed: Double, wind: Double, gust: Double) {
        let p = Config.weathers[weather] ?? (1, 1, 1)
        return (p.density * density, p.speed * speed, p.wind * wind, p.wind * gustStrength)
    }

    static func range(_ values: [Double]) -> ClosedRange<Double> {
        (values.min() ?? 0)...(values.max() ?? 0)
    }

    static let url: URL = {
        let config = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        let folder = config.appendingPathComponent("firn")
        // Settings from when the app was called Snowfall move along; fails quietly when there are none.
        try? FileManager.default.moveItem(at: config.appendingPathComponent("snowfall"), to: folder)
        return folder.appendingPathComponent("config.json")
    }()

    /// Keys missing in the file fall back to the defaults, so old files keep working.
    ///
    /// Layers are the exception: a file that has `layers` gets exactly those, so a layer can be
    /// removed. Only the values missing inside a layer are filled in, from the default layer of
    /// that name or else from "mid".
    static func decode(_ data: Data) throws -> Config {
        let defaults = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Config())) as! [String: Any]
        guard var user = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.propertyListReadCorrupt)
        }
        // "weather" was called "preset" before presets became saved looks.
        if user["weather"] == nil { user["weather"] = user["preset"] }
        var merged = merge(defaults, user)
        if let own = user["layers"] as? [String: Any], let standard = defaults["layers"] as? [String: [String: Any]] {
            merged["layers"] = Dictionary(uniqueKeysWithValues: own.map { name, layer in
                (name, merge(standard[name] ?? standard["mid"]!, layer as? [String: Any] ?? [:]))
            })
        }
        return try JSONDecoder().decode(Config.self, from: JSONSerialization.data(withJSONObject: merged))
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
        do {
            let config = try decode(data)
            // Settings added by a newer version appear in the file with their defaults.
            if !lists(config, data) { write(config) }
            return config
        } catch {
            NSLog("Firn: config not loaded, keeping previous values: \(error)")
            return nil
        }
    }

    /// Whether the file `data` holds exactly the settings of `config`: none missing, none unknown.
    static func lists(_ config: Config, _ data: Data) -> Bool {
        guard let file = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
              let full = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? NSDictionary
        else { return false }
        return file == full
    }

    static func write(_ config: Config) {
        guard let data = try? JSONEncoder().encode(config),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? json(object).write(to: url, options: .atomic)
    }

    /// Pretty JSON that prints 0.3 as 0.3, not 0.29999999999999999.
    static func json(_ object: [String: Any]) -> Data {
        func tidy(_ value: Any) -> Any {
            switch value {
            case let dict as [String: Any]: return dict.mapValues(tidy)
            case let array as [Any]: return array.map(tidy)
            case let n as NSNumber where CFGetTypeID(n) != CFBooleanGetTypeID():
                return NSDecimalNumber(string: "\(n.doubleValue)")
            default: return value
            }
        }
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? JSONSerialization.data(withJSONObject: tidy(object), options: options)) ?? Data()
    }

    /// "#RRGGBB" to 0...1 components; white on bad input.
    static func rgb(_ hex: String) -> (r: Double, g: Double, b: Double) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return (1, 1, 1) }
        return (Double(v >> 16 & 0xFF) / 255, Double(v >> 8 & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    /// 0...1 components to "#RRGGBB".
    static func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
        "#" + [r, g, b].map { String(format: "%02X", Int((min(1, max(0, $0)) * 255).rounded())) }.joined()
    }
}

/// The controls of the settings window. Each sets several values at once, scaled around the
/// defaults, and reads its position from the first of them, so the window needs no knowledge
/// of the keys. Setting a control to the position it reads leaves the defaults unchanged.
extension Config {
    private static let standard = Config()

    /// 0 calm ... 1 stormy: gusts get stronger and come more often.
    var gusts: Double {
        get { gustStrength / (2 * Config.standard.gustStrength) }
        set {
            gustStrength = newValue * 2 * Config.standard.gustStrength
            gustEverySeconds = Config.standard.gustEverySeconds.map { $0 * pow(2, 1 - 2 * newValue) }
        }
    }

    /// How hard the cursor pushes flakes away; it reaches further the harder it pushes. 0 = off.
    var cursorPush: Double {
        get { cursorStrength }
        set {
            cursorStrength = newValue
            cursorRadius = Config.standard.cursorRadius * (2 + newValue) / 3
        }
    }

    /// Glow of the wallpaper's lights; the stronger it is, the more it colours passing flakes. 0 = off.
    var glow: Double {
        get { bloom }
        set {
            bloom = newValue
            bloomTint = min(1, newValue * Config.standard.bloomTint / Config.standard.bloom)
        }
    }

    /// 0 few ... 1 many: how much of the wallpaper counts as a light.
    var lights: Double {
        get { 1 - bloomThreshold }
        set { bloomThreshold = 1 - newValue }
    }

    /// "crystals", "dots" or "picture" (the flake image, drawn in place of the crystals).
    var flakeStyle: String {
        get {
            if !flakeImage.isEmpty { return "picture" }
            return layers.values.allSatisfy { $0.shape == "dot" } ? "dots" : "crystals"
        }
        set {
            if newValue != "picture" { flakeImage = "" }
            for name in layers.keys {
                layers[name]?.shape = newValue == "dots" ? "dot" : Config.standard.layers[name]?.shape ?? "crystal"
            }
        }
    }

    /// Adds a copy of layer `name` (of the default "mid" layer when there is none) under a free
    /// name and returns that name.
    mutating func addLayer(like name: String) -> String {
        let new = (1...).lazy.map { "layer \($0)" }.first { self.layers[$0] == nil }!
        layers[new] = layers[name] ?? Config.standard.layers["mid"]
        return new
    }
}

/// Presets: a look saved under a name as a JSON file in the presets folder, which is all it
/// takes to share one. A file may list only some settings; the rest are the defaults.
extension Config {
    static let presetsFolder = url.deletingLastPathComponent().appendingPathComponent("presets")

    /// Settings that belong to this Mac and not to a look: presets neither store nor change them.
    static let ownKeys = ["enabled", "placement", "pauseInLowPowerMode", "respectReduceMotion"]

    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

    /// The look as a preset file.
    // ponytail: a flake picture travels as its path, so it only shows where that file exists.
    func preset() -> Data {
        var look = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(self))) as? [String: Any] ?? [:]
        Config.ownKeys.forEach { look[$0] = nil }
        look["madeWithVersion"] = Config.version
        return Config.json(look)
    }

    /// This config with the look of a preset file; throws when the file is not a preset.
    func applying(preset: Data) throws -> Config {
        guard var look = try JSONSerialization.jsonObject(with: preset) as? [String: Any],
              let mine = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any]
        else { throw CocoaError(.propertyListReadCorrupt) }
        Config.ownKeys.forEach { look[$0] = mine[$0] }
        return try Config.decode(JSONSerialization.data(withJSONObject: look))
    }

    /// A typed name as a file name: no folders, no hidden files. Empty when nothing usable is left.
    static func presetName(_ typed: String) -> String {
        typed.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".").union(.whitespacesAndNewlines))
    }

    static func presetURL(_ name: String) -> URL {
        presetsFolder.appendingPathComponent(presetName(name)).appendingPathExtension("json")
    }

    /// The names of the saved presets.
    static func presetNames() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: presetsFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The saved preset `name`, if it is one.
    func applying(presetNamed name: String) -> Config? {
        (try? Data(contentsOf: Config.presetURL(name))).flatMap { try? applying(preset: $0) }
    }

    func save(presetNamed name: String) throws {
        try FileManager.default.createDirectory(at: Config.presetsFolder, withIntermediateDirectories: true)
        try preset().write(to: Config.presetURL(name), options: .atomic)
    }
}
