import AppKit

struct Window {
    let id: CGWindowID
    let pid: pid_t
    let title: String
    let frame: CGRect
    let onScreen: Bool
    var isApp = false   // a running app without any window, shown as its icon
    enum Mark { case none, minimized, hidden }
    var mark = Mark.none

    static func app(_ pid: pid_t, name: String) -> Window {
        Window(id: .max - CGWindowID(pid), pid: pid, title: name, frame: CGRect(x: 0, y: 0, width: 512, height: 512), onScreen: false, isApp: true)
    }
}

struct AppInfo {
    let name: String
    let icon: CGImage?
    let regular: Bool
    var isFinder = false
}

/// Reads the window list when asked. Nothing is observed or polled between uses.
final class WindowSource {
    private var apps: [pid_t: AppInfo] = [:], largeIcons: [pid_t: CGImage] = [:]
    private let ownPID = getpid()
    private let hiddenQueue = DispatchQueue(label: "nimbletab.hidden", qos: .userInteractive)

    init() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { self?.apps[app.processIdentifier] = nil; self?.largeIcons[app.processIdentifier] = nil }
        }
        center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { self?.load(app) }
        }
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.forEach { load($0) }
    }

    func app(_ pid: pid_t) -> AppInfo {
        if let known = apps[pid] { return known }
        guard let running = NSRunningApplication(processIdentifier: pid) else { return AppInfo(name: "", icon: nil, regular: false) }
        return load(running)
    }

    @discardableResult private func load(_ app: NSRunningApplication) -> AppInfo {
        var box = CGRect(x: 0, y: 0, width: 64, height: 64)
        let info = AppInfo(name: app.localizedName ?? "", icon: app.icon?.cgImage(forProposedRect: &box, context: nil, hints: nil),
                           regular: app.activationPolicy == .regular, isFinder: app.bundleIdentifier == "com.apple.finder")
        apps[app.processIdentifier] = info
        return info
    }

    #if SELFTEST
    /// The icon files themselves, whatever icon style this Mac is set to. For the README pictures.
    func useBundleIcons(_ running: [NSRunningApplication]) {
        for app in running {
            guard let url = app.bundleURL, let file = NSImage(contentsOf: url.appendingPathComponent("Contents/Resources/icon.icns")) else { continue }
            func image(_ side: CGFloat) -> CGImage? { var box = CGRect(x: 0, y: 0, width: side, height: side); return file.cgImage(forProposedRect: &box, context: nil, hints: nil) }
            apps[app.processIdentifier] = AppInfo(name: app.localizedName ?? "", icon: image(64), regular: true)
            largeIcons[app.processIdentifier] = image(512)
        }
    }
    #endif

    /// Full-size icon, for apps shown without a window. Loading one takes a while, so the small one stands in the first time.
    func largeIcon(_ pid: pid_t) -> CGImage? {
        if let known = largeIcons[pid] { return known }
        hiddenQueue.async {
            var box = CGRect(x: 0, y: 0, width: 512, height: 512)
            guard let image = NSRunningApplication(processIdentifier: pid)?.icon?.cgImage(forProposedRect: &box, context: nil, hints: nil) else { return }
            DispatchQueue.main.async { if self.apps[pid] != nil { self.largeIcons[pid] = image } }
        }
        return app(pid).icon
    }

    /// Visible windows front to back, which is also most-recently-used order. A fraction of a millisecond.
    func visible(titlesAvailable: Bool) -> [Window] {
        let found = raw([.optionOnScreenOnly, .excludeDesktopElements]).compactMap { parse($0, onScreen: true, titlesAvailable: titlesAvailable) }
        let states = Sys.inspect(found.map(\.id))
        return found.filter { states[$0.id]?.attached != true }
    }

    /// Minimized, hidden and other-Space windows, then running apps with no window at all.
    /// Several times slower, so it runs off the main thread.
    func loadHidden(excluding shown: [Window], then done: @escaping ([Window]) -> Void) {
        let ids = Set(shown.map(\.id))
        hiddenQueue.async { [self] in
            let candidates = raw([.optionAll, .excludeDesktopElements])
                .compactMap { parse($0, onScreen: false, titlesAvailable: true) }
                .filter { !ids.contains($0.id) && Sys.belongsToSpace($0.id) }
            let states = Sys.inspect(candidates.map(\.id))
            DispatchQueue.main.async { [self] in
                var found = candidates.filter { w in
                    if let state = states[w.id], state.attached || state.isClosed { return false }
                    return app(w.pid).regular
                }
                for i in found.indices {
                    let state = states[found[i].id]
                    found[i].mark = state?.hidden == true ? .hidden : state?.minimized == true ? .minimized : .none
                }
                Set(found.map(\.pid)).forEach { _ = largeIcon($0) }   // stands in for a window that was never photographed
                let busy = Set((shown + found).map(\.pid))
                let idle = apps.filter { $0.value.regular && !$0.value.isFinder && !busy.contains($0.key) && $0.key != ownPID }
                    .sorted { $0.value.name.localizedCompare($1.value.name) == .orderedAscending }
                idle.forEach { _ = largeIcon($0.key) }
                done(found + idle.map { Window.app($0.key, name: $0.value.name) })
            }
        }
    }

    private func raw(_ options: CGWindowListOption) -> [[CFString: Any]] {
        CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]] ?? []
    }

    private func parse(_ info: [CFString: Any], onScreen: Bool, titlesAvailable: Bool) -> Window? {
        guard info[kCGWindowLayer] as? Int == 0,
              (info[kCGWindowAlpha] as? Double ?? 0) > 0,
              let pid = info[kCGWindowOwnerPID] as? pid_t, pid != ownPID,
              let id = info[kCGWindowNumber] as? CGWindowID,
              let bounds = info[kCGWindowBounds], let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary),
              frame.width >= 100, frame.height >= 60 else { return nil }
        let title = info[kCGWindowName] as? String ?? ""
        // Untitled layer-0 windows are sheets, confirmation dialogs and tooltips, not something to switch to.
        if titlesAvailable ? title.isEmpty : (frame.width < 300 || frame.height < 200) { return nil }
        return Window(id: id, pid: pid, title: title, frame: frame, onScreen: onScreen)
    }
}

enum Focus {
    private static let queue = DispatchQueue(label: "nimbletab.focus", qos: .userInteractive)
    private static let learnQueue = DispatchQueue(label: "nimbletab.learn", qos: .utility)

    /// Apps number a window only once someone asks for it, and only answer for the current Space. Asking while a window
    /// is on screen is what lets `go` reach it directly later, from another desktop or a full-screen app.
    static func learn(_ windows: [Window]) {
        guard Sys.canControlAllApps() else { return }
        let pids = Set(windows.map(\.pid))
        learnQueue.async { for pid in pids { _ = list(pid, timeout: 0.1) } }
    }

    static func go(to window: Window) {
        let app = NSRunningApplication(processIdentifier: window.pid)
        if app?.isHidden == true { app?.unhide() }
        if window.isApp {
            // Same as clicking it in the Dock: most apps answer by opening a window.
            guard let url = app?.bundleURL else { app?.activate(); return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        // Without Accessibility macOS lets us activate an app but not pick one of its windows.
        guard Sys.canControlAllApps() else { app?.activate(options: [.activateAllWindows]); return }
        let forward = { if !Sys.bringForward(window.id, pid: window.pid) { app?.activate() } }
        if window.onScreen { forward() }
        queue.async {
            if let element = find(window) ?? (window.onScreen ? nil : Sys.elementOnAnotherSpace(window.id, pid: window.pid)) {
                if !window.onScreen { forward() }
                return raise(element, window)
            }
            guard !window.onScreen else { return }
            if pressInWindowMenu(window) { app?.activate(); return }
            // Activating an app that has nothing on this Space moves to one that has; then its windows are listed.
            // It only works if the app is not active yet, hence no `forward` before this point.
            app?.activate()
            for _ in 0..<50 {
                usleep(20_000)
                if let element = find(window) { forward(); return raise(element, window) }
            }
        }
    }

    static func close(_ window: Window) {
        guard Sys.canControlAllApps() else { return }
        queue.async {
            var button: CFTypeRef?
            guard let element = find(window) ?? Sys.elementOnAnotherSpace(window.id, pid: window.pid),
                  AXUIElementCopyAttributeValue(element, kAXCloseButtonAttribute as CFString, &button) == .success, let button,
                  CFGetTypeID(button) == AXUIElementGetTypeID() else { return }
            AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        }
    }

    static func setMinimized(_ window: Window, _ minimized: Bool) {
        guard Sys.canControlAllApps() else { return }
        queue.async {
            guard let element = find(window) ?? Sys.elementOnAnotherSpace(window.id, pid: window.pid) else { return }
            AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, minimized ? kCFBooleanTrue : kCFBooleanFalse)
        }
    }

    private static func raise(_ element: AXUIElement, _ window: Window) {
        if !window.onScreen { AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    private static func list(_ pid: pid_t, timeout: Float = 0.5) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        let windows: [AXUIElement] = value(app, kAXWindowsAttribute) ?? []
        return windows
    }

    private static func find(_ window: Window) -> AXUIElement? { list(window.pid).first { Sys.windowID(of: $0) == window.id } }

    private static func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &v) == .success ? v as? T : nil
    }

    /// The app's own Window menu lists its windows on every Space. Looks only in the menu that holds Minimize, because
    /// other menus (History, Open Recent) can contain the same title and would do something else.
    private static func pressInWindowMenu(_ window: Window) -> Bool {
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &v) == .success, let bar = v,
              CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let menus: [AXUIElement] = value(bar as! AXUIElement, kAXChildrenAttribute) else { return false }
        for menu in menus.reversed() {
            guard let items = (value(menu, kAXChildrenAttribute) as [AXUIElement]?)?.first.flatMap({ value($0, kAXChildrenAttribute) as [AXUIElement]? }),
                  items.contains(where: { value($0, kAXIdentifierAttribute) == "performMiniaturize:" }) else { continue }
            let matches = items.filter { value($0, kAXTitleAttribute) == window.title }
            // Two windows with one title: the menu cannot tell which is which.
            return matches.count == 1 && AXUIElementPerformAction(matches[0], kAXPressAction as CFString) == .success
        }
        return false
    }
}
