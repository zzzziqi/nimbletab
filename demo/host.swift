// Made-up apps with made-up content for the README pictures. demo/make.sh builds one bundle per app from this file.
// `host icon <App> <iconset dir>` draws the app's icon; started as an app it opens its windows and quits after two minutes.
import AppKit

struct App { let symbol: String, top: NSColor, bottom: NSColor, windows: [(title: String, size: CGSize, draw: (CGRect) -> Void)] }
func c(_ hex: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
func fill(_ r: CGRect, _ color: NSColor, _ radius: CGFloat = 0) { color.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
func text(_ s: String, _ p: CGPoint, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .regular, mono: Bool = false) {
    (s as NSString).draw(at: p, withAttributes: [.font: mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}

func editor(_ r: CGRect) {
    let purple: UInt32 = 0xcba6f7, blue: UInt32 = 0x89b4fa, plain: UInt32 = 0xcdd6f4, grey: UInt32 = 0x7f849c
    let lines: [[(String, UInt32)]] = [
        [("func ", purple), ("show", blue), ("() {", plain)],
        [("    let ", purple), ("windows = source.", plain), ("visible", blue), ("()", plain)],
        [("    panel.", plain), ("present", blue), ("(windows)", plain)],
        [("    open = ", plain), ("true", purple)],
        [("}", plain)], [],
        [("// nothing runs between uses", grey)],
        [("func ", purple), ("close", blue), ("() {", plain)],
        [("    watch?.", plain), ("cancel", blue), ("()", plain)],
        [("    panel.", plain), ("dismiss", blue), ("()", plain)],
        [("}", plain)]]
    fill(r, c(0x1e1e2e))
    fill(CGRect(x: 0, y: 0, width: 210, height: r.height), c(0x181825))
    for (i, name) in ["Sources", "  main.swift", "  Panel.swift", "  Switcher.swift", "  Windows.swift", "README.md", "LICENSE"].enumerated() {
        text(name, CGPoint(x: 20, y: 24 + CGFloat(i) * 32), 17, c(i == 3 ? 0xffffff : 0x8a8fa8))
    }
    let font = NSFont.monospacedSystemFont(ofSize: 19, weight: .regular)
    for (i, line) in lines.enumerated() {
        let y = 24 + CGFloat(i) * 36
        text("\(i + 1)", CGPoint(x: 232, y: y), 19, c(0x565a70), mono: true)
        var x: CGFloat = 282
        for (word, color) in line { text(word, CGPoint(x: x, y: y), 19, c(color), mono: true); x += (word as NSString).size(withAttributes: [.font: font]).width }
    }
}

func page(_ r: CGRect, _ title: String, _ accent: UInt32, _ back: UInt32) {
    fill(r, c(back))
    fill(CGRect(x: 0, y: 0, width: r.width, height: 46), c(0xf1f3f6))
    fill(CGRect(x: 110, y: 10, width: r.width - 220, height: 26), .white, 13)
    text(title, CGPoint(x: 60, y: 92), 46, c(0x16181d), .bold)
    for i in 0..<3 { fill(CGRect(x: 60, y: 166 + CGFloat(i) * 22, width: [520, 470, 300][i], height: 10), c(0xc9ced8), 5) }
    fill(CGRect(x: 60, y: 248, width: 150, height: 42), c(accent), 21)
    let card = (r.width - 120) / 3
    for i in 0..<3 { fill(CGRect(x: 60 + CGFloat(i) * card, y: 334, width: card - 18, height: max(60, r.height - 384)), c(accent).withAlphaComponent([0.16, 0.28, 0.42][i]), 14) }
}

func shell(_ r: CGRect) {
    let lines: [(String, UInt32)] = [
        ("$ nimbletab status", 0xe2e8f0), ("{\"ok\":true,\"ready\":true,", 0x86efac), (" \"trigger\":\"option\"}", 0x86efac), ("$ nimbletab list", 0xe2e8f0),
        ("{\"windows\":[{\"id\":4921,", 0x93c5fd), ("  \"app\":\"Orbit\" …", 0x93c5fd), ("$ nimbletab focus 4921", 0xe2e8f0), ("{\"focused\":4921,\"ok\":true}", 0x86efac)]
    fill(r, c(0x0f172a))
    for (i, line) in lines.enumerated() { text(line.0, CGPoint(x: 30, y: 26 + CGFloat(i) * 46), 28, c(line.1), mono: true) }
}

func notes(_ r: CGRect) {
    fill(r, c(0xfffdf5))
    text("Meeting notes", CGPoint(x: 48, y: 44), 42, c(0x292524), .bold)
    for (i, cut) in ([0, 60, 20, 170, 10, 90, 40, 250, 0, 70, 20, 120, 300] as [CGFloat]).enumerated() {
        fill(CGRect(x: 48, y: 130 + CGFloat(i) * 34, width: r.width - 96 - cut, height: 11), c(0xd6d3c9), 5)
    }
}

func player(_ r: CGRect) {
    NSGradient(starting: c(0x831843), ending: c(0x1e1b4b))?.draw(in: r, angle: -60)
    fill(CGRect(x: 50, y: 60, width: 260, height: 260), c(0xf9a8d4), 18)
    text("Focus mix", CGPoint(x: 350, y: 90), 60, .white, .bold)
    text("32 songs · 2 h 10 min", CGPoint(x: 354, y: 176), 26, c(0xf9a8d4))
    for i in 0..<60 {
        let h = CGFloat(14 + 70 * abs(sin(Double(i) * 0.7) * cos(Double(i) * 0.23)))
        fill(CGRect(x: 50 + CGFloat(i) * 13.4, y: 450 - h / 2, width: 7, height: h), c(i < 24 ? 0xffffff : 0x9d5b86), 3.5)
    }
}

func chart(_ r: CGRect) {
    fill(r, .white)
    text("Q4 numbers", CGPoint(x: 48, y: 30), 46, c(0x111827), .bold)
    for (i, h) in ([90, 130, 110, 170, 150, 210, 190, 250, 230, 290, 320, 360] as [CGFloat]).enumerated() {
        fill(CGRect(x: 50 + CGFloat(i) * 73, y: 560 - h, width: 46, height: h), c(i == 11 ? 0x047857 : 0x9fe3c7), 8)
    }
}

let apps: [String: App] = [
    "Codebase": App(symbol: "chevron.left.forwardslash.chevron.right", top: c(0x3b82f6), bottom: c(0x1d4ed8), windows: [("Switcher.swift", CGSize(width: 1000, height: 640), editor)]),
    "Orbit": App(symbol: "globe", top: c(0xfb923c), bottom: c(0xea580c), windows: [
        ("Launch plan", CGSize(width: 1080, height: 700), { page($0, "Launch plan", 0xea580c, 0xffffff) }),
        ("Window switchers compared", CGSize(width: 900, height: 760), { page($0, "Compared", 0x0d9488, 0xfbfdfd) })]),
    "Shellfish": App(symbol: "terminal", top: c(0x475569), bottom: c(0x0f172a), windows: [("zsh", CGSize(width: 820, height: 520), shell)]),
    "Papermill": App(symbol: "doc.text", top: c(0xfacc15), bottom: c(0xd97706), windows: [("Meeting notes", CGSize(width: 640, height: 600), notes)]),
    "Tempo": App(symbol: "music.note", top: c(0xf472b6), bottom: c(0xbe185d), windows: [("Focus mix", CGSize(width: 900, height: 600), player)]),
    "Ledger": App(symbol: "chart.bar.fill", top: c(0x34d399), bottom: c(0x047857), windows: [("Q4 numbers", CGSize(width: 960, height: 600), chart)]),
    "Pigeon": App(symbol: "envelope.fill", top: c(0x60a5fa), bottom: c(0x2563eb), windows: []),
]

func drawIcon(_ app: App, side: Int, to path: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let u = CGFloat(side), box = NSBezierPath(roundedRect: CGRect(x: u * 0.1, y: u * 0.1, width: u * 0.8, height: u * 0.8), xRadius: u * 0.18, yRadius: u * 0.18)
    NSGradient(starting: app.top, ending: app.bottom)?.draw(in: box, angle: -90)
    let style = NSImage.SymbolConfiguration(pointSize: u * 0.36, weight: .semibold).applying(.init(paletteColors: [.white]))
    if let glyph = NSImage(systemSymbolName: app.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(style) {
        let zoom = min(1, u * 0.52 / max(glyph.size.width, glyph.size.height)), w = glyph.size.width * zoom, h = glyph.size.height * zoom
        glyph.draw(in: CGRect(x: (u - w) / 2, y: (u - h) / 2, width: w, height: h))
    }
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let arguments = CommandLine.arguments
if arguments.count > 3, arguments[1] == "icon", let app = apps[arguments[2]] {
    for side in [16, 32, 128, 256, 512] {
        drawIcon(app, side: side, to: "\(arguments[3])/icon_\(side)x\(side).png")
        drawIcon(app, side: side * 2, to: "\(arguments[3])/icon_\(side)x\(side)@2x.png")
    }
    exit(0)
}

final class Canvas: NSView {
    var paint: (CGRect) -> Void = { _ in }
    override var isFlipped: Bool { true }
    override func draw(_: NSRect) { paint(bounds) }
}
let running = NSApplication.shared
running.setActivationPolicy(.regular)
var keep: [NSWindow] = []
for (i, w) in (apps[ProcessInfo.processInfo.processName]?.windows ?? []).enumerated() {
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 120 + i * 60, y: 120 + i * 40), size: w.size), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    let canvas = Canvas()
    canvas.paint = w.draw
    window.title = w.title
    window.contentView = canvas
    window.isReleasedWhenClosed = false
    window.orderFront(nil)
    keep.append(window)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 120) { exit(0) }
running.run()
