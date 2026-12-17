import AppKit
import ServiceManagement

/// What `nimbletab <verb>` does. Every answer is one line of JSON with "ok", so scripts and agents can rely on it.
enum Commands {
    static let settingsChanged = Notification.Name((Bundle.main.bundleIdentifier ?? "nimbletab") + ".settings")

    static func run(_ arguments: [String], _ switcher: Switcher) {
        switch arguments.first {
        case "status": answer(status())
        case "use":
            guard let name = arguments.dropFirst().first, let trigger = Switcher.Trigger(rawValue: name) else { return fail("use: expected \"option\" or \"command\"") }
            UserDefaults.standard.set(trigger.rawValue, forKey: "trigger")
            DistributedNotificationCenter.default().postNotificationName(settingsChanged, object: nil, userInfo: nil, deliverImmediately: true)
            answer(["trigger": trigger.rawValue])
        case "login":
            guard let wanted = arguments.dropFirst().first, ["on", "off"].contains(wanted) else { return fail("login: expected \"on\" or \"off\"") }
            do { try wanted == "on" ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { return fail("login: \(error.localizedDescription)") }
            answer(["opensAtLogin": SMAppService.mainApp.status == .enabled])
        case "permissions":
            // Registers the app in both lists. Only a person can flip the switches.
            let control = Sys.canControlAllApps(ask: true), screen = CGRequestScreenCaptureAccess()
            let missing = [control ? nil : "Privacy_Accessibility", screen ? nil : "Privacy_ScreenCapture"].compactMap { $0 }
            if let pane = missing.first, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { answer(["accessibility": control, "screenRecording": screen]) }
        case "list", "focus":
            // These run with the caller's own permissions. Started through LaunchServices they would run with ours,
            // and any program could read window titles through us.
            guard getppid() != 1 else { return fail("\(arguments[0]): run the nimbletab command directly") }
            arguments[0] == "list" ? list(switcher, withTitles: arguments.contains("--titles")) : focus(arguments.dropFirst().first.flatMap(CGWindowID.init), switcher)
        default: fail("usage: nimbletab status | permissions | use option|command | login on|off | list [--titles] | focus <id> | restart | quit")
        }
    }

    private static func status() -> [String: Any] {
        let mine = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").filter { $0.processIdentifier != getpid() }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: "com.lwouis.alt-tab-macos").compactMap(\.localizedName)
        let control = Sys.canControlAllApps(), screen = CGPreflightScreenCaptureAccess()
        return ["version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", "path": Bundle.main.bundlePath, "running": !mine.isEmpty,
                "trigger": UserDefaults.standard.string(forKey: "trigger") ?? "option", "opensAtLogin": SMAppService.mainApp.status == .enabled,
                "permissions": ["accessibility": control, "screenRecording": screen], "ready": !mine.isEmpty && control && screen, "otherSwitchersRunning": others]
    }

    /// Titles only on request: an agent that lists windows may pass everything it reads to a remote model.
    private static func list(_ switcher: Switcher, withTitles: Bool) {
        let titles = CGPreflightScreenCaptureAccess(), shown = switcher.source.visible(titlesAvailable: titles)
        switcher.source.loadHidden(excluding: shown) { hidden in
            let windows = (shown + hidden).filter { !$0.isApp }.map { w -> [String: Any] in
                let state = w.mark == .minimized ? "minimized" : w.mark == .hidden ? "hidden" : w.onScreen ? "visible" : "otherSpace"
                return ["id": w.id, "app": switcher.source.app(w.pid).name, "pid": w.pid, "state": state,
                        "frame": [w.frame.minX, w.frame.minY, w.frame.width, w.frame.height].map { Int($0) }]
                    .merging(withTitles ? ["title": titles ? w.title : NSNull()] : [:]) { $1 }
            }
            answer(["windows": windows])
        }
    }

    private static func focus(_ id: CGWindowID?, _ switcher: Switcher) {
        guard let id else { return fail("focus: expected a window id from \"nimbletab list\"") }
        let titles = CGPreflightScreenCaptureAccess(), shown = switcher.source.visible(titlesAvailable: titles)
        switcher.source.loadHidden(excluding: shown) { hidden in
            guard let window = (shown + hidden).first(where: { $0.id == id }) else { return fail("focus: no window \(id)") }
            Focus.go(to: window)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { answer(["focused": id]) }
        }
    }

    private static func answer(_ fields: [String: Any], ok: Bool = true) {
        let all = fields.merging(["ok": ok]) { $1 }
        if let data = try? JSONSerialization.data(withJSONObject: all, options: [.sortedKeys, .withoutEscapingSlashes]) { print(String(decoding: data, as: UTF8.self)) }
        fflush(stdout)
        exit(ok ? 0 : 1)
    }
    private static func fail(_ why: String) { answer(["error": why], ok: false) }
}
