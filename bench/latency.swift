// Passive stopwatch: watches the Tab key and the on-screen window list, and reports how long each switcher
// takes from key press to panel visible. It sends no input and needs no permission; you press the keys.
// Build & run: swiftc -O bench/latency.swift -o build/latency && build/latency
import AppKit
setvbuf(stdout, nil, _IOLBF, 0)
let seconds = Double(CommandLine.arguments.dropFirst().first ?? "60")!
let names = ["AltTab", "NimbleTab"]
var results: [String: [Double]] = [:]
func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }
func panels() -> Set<String> {
    var found = Set<String>()
    for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] {
        guard let o = w["kCGWindowOwnerName"] as? String, names.contains(o), (w["kCGWindowAlpha"] as? Double ?? 0) > 0,
              let b = w["kCGWindowBounds"] as? [String: Double], b["Width"]! > 200, b["Height"]! > 100 else { continue }
        found.insert(o)
    }
    return found
}
print("Press ⌘Tab (AltTab) and ⌥Tab (NimbleTab) about 10 times each, holding the modifier for a moment. \(Int(seconds)) s…")
let end = now() + seconds * 1000
var tabWasDown = false
while now() < end {
    let down = CGEventSource.keyState(.hidSystemState, key: 48)
    let flags = CGEventSource.flagsState(.hidSystemState)
    if down, !tabWasDown, flags.contains(.maskCommand) || flags.contains(.maskAlternate), panels().isEmpty {
        let t0 = now()
        while now() - t0 < 1500 {
            if let who = panels().first { let d = now() - t0; results[who, default: []].append(d); print(String(format: "  %@ %.1f ms", who, d)); break }
            usleep(200)
        }
    }
    tabWasDown = down
    usleep(500)
}
for (who, t) in results.sorted(by: { $0.key < $1.key }) { let s = t.sorted(); print(String(format: "%@: median %.1f ms, worst %.1f ms, %d presses", who, s[s.count / 2], s.last!, s.count)) }
if results.isEmpty { print("No switcher panel was seen.") }
