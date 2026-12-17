import AppKit
import Carbon.HIToolbox

final class Switcher {
    enum Trigger: String { case option, command }

    let source = WindowSource(), thumbs = Thumbnails(), panel = SwitcherPanel()
    private let keys = HotKeys()
    private(set) var windows: [Window] = [], selected = 0, open = false
    private var hidden: [Window] = [], session = 0
    var only: Set<pid_t>?   // self-test: pretend no other app exists
    private var sameApp: pid_t?, dismissed = Set<CGWindowID>(), inTransit: [CGWindowID: Date] = [:], refreshTimer: Timer?
    private var watch: DispatchSourceTimer?, repeatTimer: Timer?
    private(set) var trigger: Trigger = .option
    private(set) var openTimes: [Double] = []

    init() {
        keys.onPress = { [weak self] in self?.press($0) }
        keys.onRelease = { [weak self] _ in self?.repeatTimer?.invalidate() }
        panel.onPick = { [weak self] i in self?.selected = i; self?.commit() }
        panel.onButton = { [weak self] i, action in self?.act(action, on: i) }
    }

    private var carbonModifier: Int { trigger == .command ? cmdKey : optionKey }
    private var flag: CGEventFlags { trigger == .command ? .maskCommand : .maskAlternate }

    @discardableResult func use(_ t: Trigger) -> Bool {
        trigger = t
        Sys.setSystemSwitcher(enabled: t != .command)
        let ok = keys.register(.next, key: kVK_Tab, modifiers: carbonModifier)
        keys.register(.previous, key: kVK_Tab, modifiers: carbonModifier | shiftKey)
        // ⌘` is already the system's own same-app shortcut, so only claim it in ⌥ mode.
        t == .option ? _ = keys.register(.sameApp, key: kVK_ANSI_Grave, modifiers: optionKey) : keys.unregister(.sameApp)
        return ok
    }

    func shutDown() { if trigger == .command { Sys.setSystemSwitcher(enabled: true) } }

    private func press(_ action: HotKeys.Action) {
        switch action {
        case .next: open ? step(1) : show(sameApp: false, backwards: false)
        case .previous: open ? step(-1) : show(sameApp: false, backwards: true)
        case .sameApp: open ? step(1) : show(sameApp: true, backwards: false)
        case .cancel: close()
        case .left: step(-1)
        case .right: step(1)
        case .up: move(to: panel.neighbor(of: selected, down: false))
        case .down: move(to: panel.neighbor(of: selected, down: true))
        case .quitApp, .closeWindow, .minimize, .hideApp: return act(action, on: selected)
        }
        if open, action != .cancel { startRepeat(action) }
    }

    /// Keys that only exist while the panel is open, so ⌘Q can never reach the app underneath by accident.
    private static let panelKeys: [(HotKeys.Action, Int)] = [
        (.cancel, kVK_Escape), (.left, kVK_LeftArrow), (.right, kVK_RightArrow), (.up, kVK_UpArrow), (.down, kVK_DownArrow),
        (.quitApp, kVK_ANSI_Q), (.closeWindow, kVK_ANSI_W), (.minimize, kVK_ANSI_M), (.hideApp, kVK_ANSI_H)]

    /// Acts on one window or its app and keeps the panel open, like the system switcher does.
    /// The keys act on the selected tile, the round buttons on the tile under the pointer; neither moves the selection.
    private func act(_ action: HotKeys.Action, on i: Int) {
        guard open, windows.indices.contains(i) else { return }
        let window = windows[i], app = NSRunningApplication(processIdentifier: window.pid)
        if window.isApp, action == .minimize || action == .closeWindow { return }
        var affected = [window.id], gone = true
        switch action {
        case .quitApp:
            guard app?.bundleIdentifier != "com.apple.finder" else { return }
            app?.terminate()   // asks politely: unsaved work still gets its save dialog
            affected = windows.filter { $0.pid == window.pid }.map(\.id)
        case .hideApp:
            gone = app?.isHidden == false
            _ = gone ? app?.hide() : app?.unhide()
            affected = windows.filter { $0.pid == window.pid }.map(\.id)
        case .minimize:
            gone = window.mark != .minimized
            Focus.setMinimized(window, gone)
        case .closeWindow:
            _ = source.largeIcon(window.pid)   // may be needed in a moment, if this was its last window
            Focus.close(window)
        default: return
        }
        // While it flies to or from the Dock a window is neither open nor minimized; its tile waits for it.
        if action == .minimize || action == .hideApp { affected.forEach { inTransit[$0] = Date().addingTimeInterval(1.2) } }
        // Letting go right after this must not bring back what was just put away.
        if gone { dismissed.formUnion(affected) } else { dismissed.subtract(affected) }
        var ticks = 0
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            ticks += 1
            guard let self, self.open, ticks <= 30 else { return timer.invalidate() }
            self.reload()
        }
    }

    private func reload() {
        let titles = CGPreflightScreenCaptureAccess(), shown = source.visible(titlesAvailable: titles), current = session
        guard titles else { return update(shown, inPlace: true) }
        source.loadHidden(excluding: shown) { [weak self] found in
            guard let self else { return }
            self.hidden = found
            if self.open, self.session == current { self.update(shown + found, inPlace: true) }
        }
    }

    /// `inPlace` keeps every tile where it is: after closing or hiding something, nothing should jump under the pointer.
    private func update(_ all: [Window], inPlace: Bool = false) {
        var new = all.filter { (sameApp == nil || $0.pid == sameApp) && only?.contains($0.pid) != false }
        if inPlace {
            let known = Set(new.map(\.id)), waiting = windows.filter { !known.contains($0.id) && inTransit[$0.id].map { $0 > Date() } == true }
            let waitingApps = Set(waiting.map(\.pid))
            new = new.filter { !($0.isApp && waitingApps.contains($0.pid)) } + waiting
            let old = Dictionary(uniqueKeysWithValues: windows.enumerated().map { ($1.id, $0) }), alive = Set(new.map(\.id))
            // An app whose last window just closed takes over that window's place as a plain icon.
            func place(_ w: Window) -> Int {
                if let i = old[w.id] { return i }
                guard w.isApp, let i = windows.firstIndex(where: { $0.pid == w.pid && !alive.contains($0.id) }) else { return .max }
                if dismissed.contains(windows[i].id) { dismissed.insert(w.id) }
                return i
            }
            new = new.enumerated().map { (place($1), $0, $1) }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
        }
        guard new.map(\.id) != windows.map(\.id) || new.map(\.onScreen) != windows.map(\.onScreen) || new.map(\.mark) != windows.map(\.mark) else { return }
        guard !new.isEmpty else { return close() }
        let keep = windows.indices.contains(selected) ? windows[selected].id : 0
        windows = new
        selected = new.firstIndex { $0.id == keep } ?? min(selected, new.count - 1)
        present()
        refreshThumbnails()
    }

    private func startRepeat(_ action: HotKeys.Action) {
        repeatTimer?.invalidate()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: NSEvent.keyRepeatDelay, repeats: false) { [weak self] _ in
            self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: max(0.05, NSEvent.keyRepeatInterval), repeats: true) { _ in
                guard let self, self.open else { return }
                switch action { case .previous, .left: self.step(-1); case .next, .sameApp, .right: self.step(1); default: break }
            }
        }
    }

    private func show(sameApp: Bool, backwards: Bool) {
        let start = DispatchTime.now().uptimeNanoseconds
        let titles = CGPreflightScreenCaptureAccess()
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        self.sameApp = sameApp ? front : nil
        dismissed.removeAll()
        let shown = source.visible(titlesAvailable: titles)
        let shownIDs = Set(shown.map(\.id)), shownPIDs = Set(shown.map(\.pid))
        // Last time's hidden windows are painted right away and corrected a few milliseconds later.
        windows = (shown + hidden.filter { !shownIDs.contains($0.id) && !($0.isApp && shownPIDs.contains($0.pid)) }).filter { !sameApp || $0.pid == front }
        session += 1
        guard !windows.isEmpty else { return }
        // Nothing visible belongs to the frontmost app (its windows are all minimized): the first entry is already "the other one".
        let frontIsFirst = windows[0].pid == front
        selected = backwards ? windows.count - 1 : (frontIsFirst && windows.count > 1 ? 1 : 0)
        open = true
        present()
        openTimes.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        if openTimes.count > 500 { openTimes.removeFirst(250) }
        for (action, key) in Self.panelKeys { keys.register(action, key: key, modifiers: carbonModifier) }
        watchForRelease()
        Focus.learn(shown)
        if titles {
            let current = session
            source.loadHidden(excluding: shown) { [weak self] found in
                guard let self else { return }
                self.hidden = found
                if self.open, self.session == current { self.update(shown + found) }
            }
        }
        // A quick tap-and-release should cost no screenshots at all.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in self?.refreshThumbnails() }
    }

    private func present() {
        panel.present(windows, selected: selected, on: targetScreen(), app: source.app, largeIcon: source.largeIcon, thumb: thumbs.cached)
    }

    private func refreshThumbnails() {
        guard open, Sys.canCapture else { return }
        var order = windows
        if order.indices.contains(selected) { order.insert(order.remove(at: selected), at: 0) }
        thumbs.refresh(order, pixelHeight: panel.thumbPixelHeight) { [weak self] id, image in self?.panel.update(id, image) }
    }

    private func targetScreen() -> NSScreen {
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        if let f = windows.first(where: \.onScreen)?.frame {
            let center = CGPoint(x: f.midX, y: primaryTop - f.midY)
            if let s = NSScreen.screens.first(where: { $0.frame.contains(center) }) { return s }
        }
        return NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens[0]
    }

    private func step(_ d: Int) { if open, !windows.isEmpty { move(to: (selected + d + windows.count) % windows.count) } }
    private func move(to i: Int) {
        guard open else { return }
        if i != selected { dismissed.removeAll() }   // coming back to a tile later is a deliberate choice
        selected = i
        panel.select(i)
    }

    /// Runs only while the panel is open. Reading modifier state needs no permission and no event tap.
    private func watchForRelease() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(4), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            guard let self, self.open else { return }
            if !CGEventSource.flagsState(.combinedSessionState).contains(self.flag) { self.commit() }
        }
        timer.resume()
        watch = timer
    }

    private func commit() {
        guard open else { return }
        let target = windows.indices.contains(selected) ? windows[selected] : nil
        close()
        if let target, !dismissed.contains(target.id) { Focus.go(to: target) }
    }

    private func close() {
        open = false
        watch?.cancel(); watch = nil
        repeatTimer?.invalidate()
        refreshTimer?.invalidate()
        inTransit.removeAll()
        thumbs.stop()
        panel.dismiss()
        Self.panelKeys.forEach { keys.unregister($0.0) }
    }

    /// Pays the one-time costs (fonts, layers, first window ordering) at launch, invisibly, instead of on first use.
    func prewarm() {
        let titles = CGPreflightScreenCaptureAccess()
        windows = source.visible(titlesAvailable: titles)
        guard !windows.isEmpty else { return }
        Focus.learn(windows)
        panel.alphaValue = 0
        present()
        panel.dismiss()
        panel.alphaValue = 1
        if titles { source.loadHidden(excluding: windows) { [weak self] in self?.hidden = $0 } }
    }

    #if SELFTEST

    /// Runs one panel command on a window picked by id, never by position, so a test cannot hit the wrong app.
    func perform(_ action: HotKeys.Action, on id: CGWindowID) -> (stillOpen: Bool, refocuses: Bool)? {
        windows = source.visible(titlesAvailable: true)
        guard let i = windows.firstIndex(where: { $0.id == id }) else { return nil }
        selected = i; open = true; session += 1; dismissed.removeAll()
        present(); act(action, on: i)
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        defer { close() }
        return (open, !dismissed.contains(id))
    }

    /// Opens the panel without waiting for a modifier key to be let go.
    func rehearse() {
        session += 1; dismissed.removeAll(); selected = 0; open = true
        let shown = source.visible(titlesAvailable: true), current = session
        windows = shown.filter { only?.contains($0.pid) != false }
        present()
        refreshThumbnails()
        source.loadHidden(excluding: shown) { [weak self] found in if self?.session == current { self?.update(shown + found) } }
    }
    func endRehearsal() { close() }
    func pick(_ i: Int) { move(to: i) }

    func benchmark(rounds: Int) -> String {
        func stats(_ t: [Double]) -> String { let s = t.sorted(); return String(format: "median %.2f ms   p95 %.2f ms   max %.2f ms", s[s.count / 2], s[Int(Double(s.count) * 0.95)], s.last!) }
        func time(_ f: () -> Void) -> Double { let a = DispatchTime.now().uptimeNanoseconds; f(); return Double(DispatchTime.now().uptimeNanoseconds - a) / 1e6 }
        let titles = CGPreflightScreenCaptureAccess()
        prewarm()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        var list: [Double] = [], paint: [Double] = [], move: [Double] = []
        for _ in 0..<rounds {
            list.append(time { windows = source.visible(titlesAvailable: titles) })
            selected = min(1, windows.count - 1)
            paint.append(time { present() })
            move.append(time { panel.select(windows.count - 1) })
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            panel.dismiss()
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        var out = "windows: \(windows.count) visible, \(hidden.count) hidden\n"
        out += "list windows     \(stats(list))\nlay out + show   \(stats(paint))\nmove selection   \(stats(move))\n"
        out += "key to panel     \(stats(zip(list, paint).map(+)))\n"
        return out
    }
    #endif
}
