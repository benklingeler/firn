// Waits until a running Firn shows a window on every screen and has filled in its config file.
// Run through scripts/smoke.sh.
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let pid = pid_t(arguments[1]) else {
    print("usage: smoke <process ID> <config file>")
    exit(2)
}
let config = URL(fileURLWithPath: arguments[2])

func sizes(_ frames: [CGRect]) -> [String] {
    frames.map { "\(Int($0.width))x\(Int($0.height))" }.sorted()
}

/// The windows of the process that are as large as a screen. Their contents would need the Screen Recording permission.
func snowWindows(on screens: [String]) -> [String] {
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let own = all.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid }
    let frames = own.compactMap { CGRect(dictionaryRepresentation: $0[kCGWindowBounds as String] as! CFDictionary) }
    return sizes(frames).filter(screens.contains)
}

func configIsFilledIn() -> Bool {
    guard let data = try? Data(contentsOf: config),
        let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return false }
    return settings["layers"] != nil && settings["weather"] != nil
}

let screens = sizes(NSScreen.screens.map(\.frame))
guard !screens.isEmpty else {
    print("smoke test failed: no screen, so there is nothing to snow on")
    exit(1)
}
let deadline = Date(timeIntervalSinceNow: 15)
while Date() < deadline {
    guard kill(pid, 0) == 0 else {
        print("smoke test failed: Firn quit")
        exit(1)
    }
    if snowWindows(on: screens) == screens && configIsFilledIn() {
        print("smoke test ok: snow window on \(screens.joined(separator: ", "))")
        exit(0)
    }
    usleep(200_000)
}
print("smoke test failed after 15 s: windows \(snowWindows(on: screens)) for screens \(screens), config filled in: \(configIsFilledIn())")
exit(1)
