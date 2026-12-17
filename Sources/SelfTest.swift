#if SELFTEST
import AppKit
import Carbon.HIToolbox

/// `NimbleTab --selftest` drives the already-running copy with real key events and checks what happens on screen.
/// Needs the same Accessibility permission as the app itself. Only in `scripts/build.sh --dev` builds. bench/testhost.swift supplies the windows.
enum SelfTest {
    private static let source = WindowSource()
    private static let keys = CGEventSource(stateID: .hidSystemState)

    private static func key(_ code: Int, _ down: Bool, _ flags: CGEventFlags) {
        let e = CGEvent(keyboardEventSource: keys, virtualKey: CGKeyCode(code), keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
    }
    private static func tap(_ code: Int, _ flags: CGEventFlags) { key(code, true, flags); usleep(15_000); key(code, false, flags) }
    private static func pause(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    private static func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }
    private static func front() -> Window? { source.visible(titlesAvailable: true).first }

    private static func panelVisible(_ owner: String) -> Bool {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []).contains {
            guard $0[kCGWindowOwnerName] as? String == owner, ($0[kCGWindowAlpha] as? Double ?? 0) > 0, ($0[kCGWindowLayer] as? Int ?? 0) > 0,
                  let b = $0[kCGWindowBounds], let r = CGRect(dictionaryRepresentation: b as! CFDictionary) else { return false }
            return r.width > 200 && r.height > 90
        }
    }

    private static func all() -> [Window] {
        let shown = source.visible(titlesAvailable: true)
        var out: [Window]?
        source.loadHidden(excluding: shown) { out = shown + $0 }
        while out == nil { pause(0.005) }
        return out!
    }

    /// Opens the switcher, steps to the window, lets go, and reports whether that exact window ended up in front.
    private static func switchTo(_ title: String, modifier: (code: Int, flag: CGEventFlags)) -> String {
        let windows = all()
        guard let index = windows.firstIndex(where: { $0.title == title }) else { return "FAIL not listed (\(windows.count) windows)" }
        guard index > 0 else { return "FAIL already in front" }
        let before = windows[index]
        key(modifier.code, true, modifier.flag)
        // When the current app has no window, the first press already lands on the first tile instead of the second.
        let startsAtFirst = windows[0].pid != NSWorkspace.shared.frontmostApplication?.processIdentifier
        for _ in 0..<(index + (startsAtFirst ? 1 : 0)) { tap(kVK_Tab, modifier.flag); pause(0.04) }
        pause(0.15)
        key(modifier.code, false, [])
        let start = now()
        while now() - start < 2500 {
            if let f = front(), f.id == before.id || (before.isApp && f.pid == before.pid) { return String(format: "ok   position %d, %@, %.0f ms after release", index, before.onScreen ? "visible" : "hidden", now() - start) }
            pause(0.005)
        }
        return "FAIL wanted \(before.id) at \(index), in front: \(front()?.id ?? 0) \(front()?.title ?? "nothing")"
    }

    private static func latency(_ owner: String, _ modifier: (code: Int, flag: CGEventFlags), rounds: Int) -> String {
        var times: [Double] = [], missed = 0
        for _ in 0..<rounds {
            key(modifier.code, true, modifier.flag)
            pause(0.03)
            let start = now()
            key(kVK_Tab, true, modifier.flag)
            var seen = false
            while now() - start < 1000 { if panelVisible(owner) { seen = true; break }; usleep(100) }
            seen ? times.append(now() - start) : (missed += 1)
            key(kVK_Tab, false, modifier.flag)
            pause(0.12)
            tap(kVK_Escape, modifier.flag)
            pause(0.05)
            key(modifier.code, false, [])
            pause(0.25)
        }
        guard !times.isEmpty else { return "\(owner): panel never seen" }
        let s = times.sorted()
        return String(format: "%@: median %.1f ms, best %.1f, p90 %.1f, worst %.1f (%d of %d)", owner, s[s.count / 2], s[0], s[s.count * 9 / 10], s.last!, s.count, rounds)
    }

    /// Records the README pictures: the real panel, showing only the made-up apps from demo/.
    private static func demo(to folder: String) {
        let test = Switcher(), apps = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier?.hasPrefix("demo.nimbletab.") == true }
        guard !apps.isEmpty else { return print("demo: FAIL run the apps from demo/make.sh first") }
        test.only = Set(apps.map(\.processIdentifier))
        test.source.useBundleIcons(apps)
        let canvas = CGSize(width: 1512, height: 850)
        var frames: [(Double, Data)] = [], pointer: CGPoint?, hand = false, caps: [String] = [], began = 0.0
        func picture(scale: CGFloat) -> NSBitmapImageRep? {
            guard let image = Sys.capture(CGWindowID(test.panel.windowNumber), sharp: true) else { return nil }
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width * scale), pixelsHigh: Int(canvas.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = canvas
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSGraphicsContext.current?.imageInterpolation = .high
            NSGradient(colors: [NSColor(srgbRed: 1, green: 0.72, blue: 0.42, alpha: 1), NSColor(srgbRed: 0.93, green: 0.38, blue: 0.36, alpha: 1), NSColor(srgbRed: 0.36, green: 0.25, blue: 0.55, alpha: 1)])?
                .draw(in: CGRect(origin: .zero, size: canvas), angle: -55)
            let size = test.panel.frame.size, at = CGRect(x: (canvas.width - size.width) / 2, y: (canvas.height - size.height) / 2 + 26, width: size.width, height: size.height)
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.4); shadow.shadowBlurRadius = 40; shadow.shadowOffset = CGSize(width: 0, height: -14)
            NSGraphicsContext.saveGraphicsState(); shadow.set()
            NSImage(cgImage: image, size: size).draw(in: at)
            NSGraphicsContext.restoreGraphicsState()
            if let p = pointer {
                let cursor = hand ? NSCursor.pointingHand : NSCursor.arrow, s = cursor.image.size
                cursor.image.draw(in: CGRect(x: at.minX + p.x - cursor.hotSpot.x * 1.3, y: at.maxY - p.y + cursor.hotSpot.y * 1.3 - s.height * 1.3, width: s.width * 1.3, height: s.height * 1.3))
            }
            var x = canvas.width / 2 - CGFloat(caps.map { $0.count > 1 ? 92 : 56 }.reduce(0, +) + 10 * max(0, caps.count - 1)) / 2
            for cap in caps {
                let w: CGFloat = cap.count > 1 ? 92 : 56, box = CGRect(x: x, y: 34, width: w, height: 56), words = [NSAttributedString.Key.font: NSFont.systemFont(ofSize: 26, weight: .semibold), .foregroundColor: NSColor.white]
                NSColor.black.withAlphaComponent(0.45).setFill(); NSBezierPath(roundedRect: box, xRadius: 13, yRadius: 13).fill()
                let t = (cap as NSString).size(withAttributes: words)
                (cap as NSString).draw(at: CGPoint(x: box.midX - t.width / 2, y: box.midY - t.height / 2), withAttributes: words)
                x += w + 10
            }
            return rep
        }
        func record(_ seconds: Double) {
            let end = now() + seconds * 1000
            repeat {
                let next = now() + 40
                if let rep = picture(scale: 1), let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.95]) { frames.append((now() - began, data)) }
                pause(max(0.002, (next - now()) / 1000))
            } while now() < end
        }
        func save(_ name: String) { try? picture(scale: 2)?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/\(name).png")) }
        func glide(to p: CGPoint, _ seconds: Double) {
            let from = pointer ?? CGPoint(x: p.x + 160, y: p.y + 190), start = now()
            while now() - start < seconds * 1000 {
                let t = (now() - start) / seconds / 1000, e = t * t * (3 - 2 * t)
                pointer = CGPoint(x: from.x + (p.x - from.x) * e, y: from.y + (p.y - from.y) * e)
                test.panel.pretend(pointer: pointer); record(0.02)
            }
            pointer = p; test.panel.pretend(pointer: p)
        }
        test.rehearse(); test.pick(1); pause(1.5)   // previews arrive
        print("demo windows: \(test.windows.map(\.title))")
        began = now(); caps = ["⌥", "Tab"]
        record(0.7)
        for i in 2...4 where i < test.windows.count { test.pick(i); record(0.45) }
        save("panel")
        caps = ["⌥"]
        if let i = test.windows.firstIndex(where: { $0.title == "Launch plan" }), let p = test.panel.buttonCenter(.minimize, on: i).map(test.panel.inPanel) {
            glide(to: CGPoint(x: p.x + 60, y: p.y + 70), 0.6); record(0.2)
            glide(to: p, 0.35); hand = true; record(0.7)
            save("buttons")
            test.panel.pretendPress(at: p, down: true); record(0.15)
            test.panel.pretendPress(at: p, down: false); hand = true; record(1.6)
            hand = false; glide(to: CGPoint(x: p.x + 130, y: p.y + 330), 0.5)
        }
        pointer = nil; test.panel.pretend(pointer: nil)
        caps = ["⌥", "Tab"]; test.pick(5); record(0.45); test.pick(6); record(0.9)
        test.endRehearsal()
        var list = "ffconcat version 1.0\n"
        for (i, f) in frames.enumerated() {
            let name = String(format: "frame%04d.jpg", i)
            try? f.1.write(to: URL(fileURLWithPath: "\(folder)/\(name)"))
            list += "file \(name)\nduration \(String(format: "%.4f", ((i + 1 < frames.count ? frames[i + 1].0 : f.0 + 900) - f.0) / 1000))\n"
        }
        try? list.write(toFile: folder + "/frames.txt", atomically: true, encoding: .utf8)
        print("demo: \(frames.count) frames over \(Int((frames.last?.0 ?? 0) / 1000)) s")
    }

    /// Hovers and clicks the round buttons with the real pointer, in a panel that holds nothing but the test windows.
    private static func buttons(pictures: String) {
        let test = Switcher()
        test.only = Set(NSWorkspace.shared.runningApplications.filter { $0.executableURL?.lastPathComponent == "testhost" }.map(\.processIdentifier))
        guard !test.only!.isEmpty else { return print("buttons: FAIL no test windows") }
        let home = CGEvent(source: nil)?.location ?? .zero
        func pause(_ seconds: Double) {   // also hands mouse events to the panel, which a bare run loop does not
            let end = Date().addingTimeInterval(seconds)
            while Date() < end { if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) } }
        }
        func mouse(_ type: CGEventType, _ p: CGPoint) { CGEvent(mouseEventSource: keys, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap) }
        func shot(_ name: String) {
            guard let image = Sys.capture(CGWindowID(test.panel.windowNumber), sharp: true) else { return }
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: pictures + "/" + name + ".png"))
        }
        func isHand() -> Bool? { NSCursor.currentSystem.map { $0.image.size == NSCursor.pointingHand.image.size && $0.hotSpot == NSCursor.pointingHand.hotSpot } }
        func press(_ action: HotKeys.Action, _ title: String, picture: String? = nil, check: (Window, Window?) -> Bool) {
            test.rehearse(); pause(0.6)
            let selectedBefore = test.windows.indices.contains(test.selected) ? test.windows[test.selected].id : 0
            guard let i = test.windows.firstIndex(where: { $0.title == title }), let p = test.panel.buttonCenter(action, on: i) else { return print("\(action) on \(title): FAIL not offered; \(test.windows.map(\.title))") }
            let before = test.windows[i]
            for d in [12.0, 8, 4, 2, 0] { mouse(.mouseMoved, CGPoint(x: p.x + d, y: p.y + d)); pause(0.04) }
            pause(0.15)
            let untouched = test.windows.indices.contains(test.selected) && test.windows[test.selected].id == selectedBefore
            if let picture { pause(0.2); shot(picture) }
            mouse(.leftMouseDown, p); pause(0.04); mouse(.leftMouseUp, p); pause(1.4)
            let after = test.windows.indices.contains(i) ? test.windows[i] : nil
            let ok = check(before, after)
            print("\(action) button on \(title): \(untouched && ok && test.open ? "ok" : "FAIL selectionUntouched=\(untouched) effect=\(ok) open=\(test.open) now=\(String(describing: after?.title)) \(String(describing: after?.mark))")")
            if picture != nil { shot(picture! + "-after") }
            test.endRehearsal(); pause(0.3)
        }
        test.rehearse(); pause(0.6)
        let ghosts = test.windows.filter { $0.title.hasPrefix("FT closed") || $0.title == "FT fullscreen" }
        let marks = test.windows.map { "\($0.title)=\($0.isApp ? "app" : "\($0.mark)")" }
        print("closed windows are not listed: \(ghosts.isEmpty ? "ok" : "FAIL \(ghosts.map(\.title))")")
        print("marks: \(marks.contains("FT hidden=hidden") && marks.contains("FT minimized=minimized") && marks.contains("testhost=app") ? "ok" : "FAIL") \(marks)")
        test.endRehearsal()
        press(.minimize, "FT two", picture: "minimize") { b, a in a?.id == b.id && a?.mark == .minimized }
        press(.minimize, "FT two") { b, a in a?.id == b.id && a?.mark == Window.Mark.none && a?.onScreen == true }
        press(.hideApp, "FT one") { b, a in a?.id == b.id && a?.mark == .hidden }
        press(.hideApp, "FT one") { b, a in a?.id == b.id && a?.mark == Window.Mark.none }
        // The pointer turns into a hand over the buttons only, although this app stays in the background as in real use.
        if let other = source.visible(titlesAvailable: true).first(where: { test.only!.contains($0.pid) }) { Focus.go(to: other); pause(0.5) }
        test.rehearse(); pause(0.6)
        if let i = test.windows.firstIndex(where: { $0.title == "FT two" }), let p = test.panel.buttonCenter(.closeWindow, on: i) {
            let off = CGPoint(x: p.x + 60, y: p.y + 110)
            mouse(.mouseMoved, CGPoint(x: off.x + 4, y: off.y)); pause(0.05); mouse(.mouseMoved, off); pause(0.3)
            let before = isHand(); shot("idle")
            mouse(.mouseMoved, CGPoint(x: p.x + 4, y: p.y)); pause(0.05); mouse(.mouseMoved, p); pause(0.3)
            let over = isHand()
            mouse(.mouseMoved, CGPoint(x: off.x + 4, y: off.y)); pause(0.05); mouse(.mouseMoved, off); pause(0.3)
            let after = isHand()
            mouse(.mouseMoved, p); pause(0.2)
            test.endRehearsal(); pause(0.2)
            let closed = isHand(), background = !NSApp.isActive
            print("hand pointer over buttons only: \(background && before == false && over == true && after == false && closed == false ? "ok" : "FAIL") background=\(background) before=\(before as Any) over=\(over as Any) after=\(after as Any) panelClosed=\(closed as Any)")
        }
        test.endRehearsal(); pause(0.3)
        // Pressing a button and sliding off before letting go must do nothing.
        test.rehearse(); pause(0.6)
        if let i = test.windows.firstIndex(where: { $0.title == "FT solo" }), let p = test.panel.buttonCenter(.closeWindow, on: i) {
            mouse(.mouseMoved, CGPoint(x: p.x + 6, y: p.y)); pause(0.05); mouse(.mouseMoved, p); pause(0.2)
            mouse(.leftMouseDown, p); pause(0.25); shot("pressed")
            for d in [10.0, 30, 60, 90] { mouse(.leftMouseDragged, CGPoint(x: p.x, y: p.y + d)); pause(0.03) }
            mouse(.leftMouseUp, CGPoint(x: p.x, y: p.y + 90)); pause(0.6)
            print("sliding off a button cancels it: \(test.open && test.windows.contains { $0.title == "FT solo" && $0.onScreen } ? "ok" : "FAIL")")
        } else { print("sliding off: FAIL test window not found") }
        test.endRehearsal(); pause(0.3)
        press(.hideApp, "FT one", picture: "hide") { b, a in a?.mark == .hidden }
        press(.hideApp, "FT one") { b, a in a?.mark == Window.Mark.none }
        press(.closeWindow, "FT solo", picture: "close") { b, a in a?.pid == b.pid && a?.isApp == true }
        press(.quitApp, "FT one") { b, _ in kill(b.pid, 0) != 0 }
        CGWarpMouseCursorPosition(home)
    }

    static func run(_ arguments: [String]) {
        setvbuf(stdout, nil, _IOLBF, 0)
        print("accessibility \(Sys.canControlAllApps()), screen recording \(CGPreflightScreenCaptureAccess())")
        guard Sys.canControlAllApps(), CGPreflightScreenCaptureAccess() else { return }
        let option = (code: kVK_Option, flag: CGEventFlags.maskAlternate), command = (code: kVK_Command, flag: CGEventFlags.maskCommand)
        let modifier = arguments.contains("--command") ? command : option
        let home = front(), began = now()
        // Someone using the Mac meanwhile changes the selection by clicking, which is not the switcher's fault.
        defer {
            let quiet = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved) * 1000
            if quiet < now() - began { print("note: the mouse moved during this run, results may be off if it clicked") }
        }
        if let i = arguments.firstIndex(of: "--switch") {
            for title in arguments[(i + 1)...].filter({ !$0.hasPrefix("--") }) { print("switch to \(title): \(switchTo(title, modifier: modifier))"); pause(0.5) }
        }
        if arguments.contains("--who") {
            // Which process answers ⌘Tab right now?
            let names = { Set((CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []).compactMap { w -> String? in
                guard let l = w[kCGWindowLayer] as? Int, l > 0, (w[kCGWindowAlpha] as? Double ?? 0) > 0, let b = w[kCGWindowBounds], let r = CGRect(dictionaryRepresentation: b as! CFDictionary) else { return nil }
                return "\(w[kCGWindowOwnerName] ?? "?") layer \(l) \(Int(r.width))x\(Int(r.height))" }) }
            let before = names()
            key(command.code, true, command.flag); pause(0.05); tap(kVK_Tab, command.flag); pause(0.6)
            print("new on ⌘Tab: \(names().subtracting(before).sorted())")
            tap(kVK_Escape, command.flag); pause(0.05); key(command.code, false, []); pause(0.3)
        }
        if let i = arguments.firstIndex(of: "--shoot") {
            // Saves a picture of whichever switcher panel ⌘Tab opens.
            let owner = arguments[i + 1], path = arguments[i + 2]
            key(command.code, true, command.flag); pause(0.05); tap(kVK_Tab, command.flag); pause(1.2)
            for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? [] {
                guard w[kCGWindowOwnerName] as? String == owner, (w[kCGWindowLayer] as? Int ?? 0) > 50, let id = w[kCGWindowNumber] as? CGWindowID,
                      let b = w[kCGWindowBounds], let r = CGRect(dictionaryRepresentation: b as! CFDictionary), r.width > 200, let image = Sys.capture(id) else { continue }
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                print("\(owner) panel \(Int(r.width))x\(Int(r.height)) at \(Int(r.minX)),\(Int(r.minY)), picture \(image.width)x\(image.height)")
            }
            tap(kVK_Escape, command.flag); pause(0.05); key(command.code, false, []); pause(0.3)
        }
        if arguments.contains("--toggle"), let a = home {
            // A fast tap must flip between the two most recent windows.
            func flip() -> Window? { key(modifier.code, true, modifier.flag); tap(kVK_Tab, modifier.flag); key(modifier.code, false, []); pause(0.5); return front() }
            let b = flip(), c = flip()
            print("quick toggle: \(b?.id != a.id && c?.id == a.id ? "ok" : "FAIL")")
        }
        if arguments.contains("--cancel") {
            let before = front()?.id
            key(modifier.code, true, modifier.flag); tap(kVK_Tab, modifier.flag); pause(0.1)
            let opened = panelVisible("NimbleTab")
            tap(kVK_Escape, modifier.flag); pause(0.1)
            let closed = !panelVisible("NimbleTab")
            key(modifier.code, false, []); pause(0.2)
            print("Esc cancels: \(opened && closed && front()?.id == before ? "ok" : "FAIL opened=\(opened) closed=\(closed)")")
        }
        if arguments.contains("--actions") {
            func find(_ title: String) -> Window? { source.visible(titlesAvailable: true).first { $0.title == title } }
            // Real keys for the harmless one: hold the modifier, go to the window, press M, let go.
            if let i = all().firstIndex(where: { $0.title == "FT two" }), i > 0 {
                key(modifier.code, true, modifier.flag)
                for _ in 0..<i { tap(kVK_Tab, modifier.flag); pause(0.04) }
                tap(kVK_ANSI_M, modifier.flag); pause(1.2)
                let gone = find("FT two") == nil, open = panelVisible("NimbleTab")
                key(modifier.code, false, []); pause(0.6)
                print("M minimizes, panel stays, window stays away: \(gone && open && find("FT two") == nil ? "ok" : "FAIL gone=\(gone) open=\(open)")")
            } else { print("M: FAIL test window not found") }
            let own = Switcher()
            if let w = find("FT one") {
                let r = own.perform(.closeWindow, on: w.id)
                print("W closes one window: \(find("FT one") == nil && kill(w.pid, 0) == 0 && r?.stillOpen == true && r?.refocuses == false ? "ok" : "FAIL \(String(describing: r))")")
            } else { print("W: FAIL test window not found") }
            if let w = find("FT three") {
                let r = own.perform(.quitApp, on: w.id)
                print("Q quits the app: \(kill(w.pid, 0) != 0 && r?.stillOpen == true && r?.refocuses == false ? "ok" : "FAIL \(String(describing: r))")")
            } else { print("Q: FAIL test window not found") }
        }
        if let i = arguments.firstIndex(of: "--demo") { return demo(to: arguments[i + 1]) }
        if let i = arguments.firstIndex(of: "--buttons") { buttons(pictures: arguments[i + 1]) }
        if arguments.contains("--latency") {
            let rounds = arguments.firstIndex(of: "--latency").flatMap { arguments.dropFirst($0 + 1).first }.flatMap(Int.init) ?? 15
            print("windows: \(all().filter { !$0.isApp }.count)")
            for (owner, id) in [("NimbleTab", Bundle.main.bundleIdentifier ?? ""), ("AltTab", "com.lwouis.alt-tab-macos")]
            where NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != getpid() }) { print(latency(owner, modifier, rounds: rounds)) }
        }
        if let home { Focus.go(to: home); pause(0.5) }
    }
}
#endif
