// Throwaway app with one window of each awkward kind, for NimbleTab --selftest. Quits by itself.
import AppKit
let a = NSApplication.shared
a.setActivationPolicy(.regular)
var keep: [NSWindow] = []
if !CommandLine.arguments.contains("nomenu") {   // what nearly every real app has
    let bar = NSMenu(), appItem = NSMenuItem(), windowItem = NSMenuItem(), windowMenu = NSMenu(title: "Window")
    appItem.submenu = NSMenu(); windowItem.submenu = windowMenu
    windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    bar.addItem(appItem); bar.addItem(windowItem); a.mainMenu = bar; a.windowsMenu = windowMenu
}
func make(_ title: String, _ i: Int) -> NSWindow {
    let w = NSWindow(contentRect: CGRect(x: 160 + i * 70, y: 180 + i * 50, width: 460, height: 280), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    w.title = title; w.isReleasedWhenClosed = false; w.orderFront(nil); keep.append(w); return w
}
// "fullscreen": also a full-screen window in the same app. "alone": nothing but a full-screen window, as a second app.
// "hidden": an app with one window that hides itself. "empty": an app without any window.
let alone = CommandLine.arguments.contains("alone")
final class Reopen: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows visible: Bool) -> Bool { if !visible { make("FT reopened", 7).makeKeyAndOrderFront(nil) }; return false }
}
let reopen = Reopen()
a.delegate = reopen   // like most apps: choosing it without a window opens one
if CommandLine.arguments.contains("solo") {
    _ = make("FT solo", 5)
    let closed = make("FT closed", 6)   // kept in memory after closing, as many apps do
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { closed.close() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 90) { exit(0) }
    a.run()
}
if CommandLine.arguments.contains("empty") || CommandLine.arguments.contains("hidden") {
    if CommandLine.arguments.contains("hidden") { _ = make("FT hidden", 1); let c = make("FT closed then hidden", 2); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { c.close() }; DispatchQueue.main.asyncAfter(deadline: .now() + 1) { a.hide(nil) } }
    DispatchQueue.main.asyncAfter(deadline: .now() + 90) { exit(0) }
    a.run()
}
if !alone {
    _ = make("FT one", 0); _ = make("FT two", 1)
    let small = make("FT minimized", 2)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { small.miniaturize(nil) }
}
if CommandLine.arguments.contains("three") { _ = make("FT three", 4) }
let full = make(alone ? "FT other app" : "FT fullscreen", 3)
if alone || CommandLine.arguments.contains("fullscreen") { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { full.collectionBehavior = .fullScreenPrimary; full.toggleFullScreen(nil) } } else { full.orderOut(nil) }
DispatchQueue.main.asyncAfter(deadline: .now() + 90) { exit(0) }
a.run()
