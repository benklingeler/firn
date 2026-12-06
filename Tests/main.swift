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

// Tint parsing.
assert(Config.rgb("#FF8000") == (1, 128.0 / 255, 0))
assert(Config.rgb("garbage") == (1, 1, 1))

print("config check ok")
