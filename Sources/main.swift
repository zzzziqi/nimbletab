import AppKit
import ServiceManagement

private let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
/// Two languages, side by side where they are used.
func L(_ english: String, _ chineseText: String) -> String { chinese ? chineseText : english }

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let switcher = Switcher()
    private var item: NSStatusItem!
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_: Notification) {
        if let i = CommandLine.arguments.firstIndex(of: "--cli") { return Commands.run(Array(CommandLine.arguments.dropFirst(i + 1)), switcher) }
        #if SELFTEST   // never in a release: these would lend this app's permissions to whoever starts them
        if let i = CommandLine.arguments.firstIndex(of: "--bench") {
            let rounds = CommandLine.arguments.dropFirst(i + 1).first.flatMap(Int.init) ?? 30
            print(switcher.benchmark(rounds: rounds)); fflush(stdout); exit(0)
        }
        if CommandLine.arguments.contains("--selftest") { SelfTest.run(CommandLine.arguments); exit(0) }
        #endif
        // The system switcher must come back however we exit, or ⌘Tab would be dead until logout.
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: s, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume()
            signals.append(src)
        }
        for s in [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT] { signal(s) { Sys.setSystemSwitcher(enabled: true); signal($0, SIG_DFL); raise($0) } }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = menuBarIcon()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        switcher.prewarm()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [switcher] _ in
            Focus.learn(switcher.source.visible(titlesAvailable: CGPreflightScreenCaptureAccess()))
        }
        apply(Switcher.Trigger(rawValue: UserDefaults.standard.string(forKey: "trigger") ?? "") ?? .option)
        DistributedNotificationCenter.default().addObserver(forName: Commands.settingsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.apply(Switcher.Trigger(rawValue: UserDefaults.standard.string(forKey: "trigger") ?? "") ?? .option)
        }
        // Explain once; afterwards the menu shows what is still missing.
        if !UserDefaults.standard.bool(forKey: "asked") {
            UserDefaults.standard.set(true, forKey: "asked")
            if !Sys.canControlAllApps() || !CGPreflightScreenCaptureAccess() { welcome() }
        }
    }

    private func welcome() {
        let alert = NSAlert()
        alert.messageText = L("NimbleTab is in your menu bar", "NimbleTab 已经在菜单栏里了")
        alert.informativeText = L("""
            Hold ⌥ and press Tab to switch windows. You can change it to ⌘Tab in the menu.

            macOS will now ask for two permissions:
            • Accessibility, to bring the window you pick to the front
            • Screen Recording, to show window titles and previews

            NimbleTab has no network code. Nothing leaves your Mac.
            """, """
            按住 ⌥ 再按 Tab 切换窗口。想用 ⌘Tab 可以在菜单里改。

            接下来系统会问你要两个权限：
            • 辅助功能：把你选中的窗口调到最前面
            • 屏幕录制：显示窗口标题和预览图

            NimbleTab 没有任何联网代码，内容不会离开你的电脑。
            """)
        alert.addButton(withTitle: L("Continue", "继续"))
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        if !Sys.canControlAllApps() { askAX() }
        if !CGPreflightScreenCaptureAccess() { askScreen() }
    }

    /// The logo reduced to one colour: a window behind, and one in front with the Tab arrow cut out.
    private func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: true) { _ in
            NSColor.black.set()
            let back = NSBezierPath(roundedRect: NSRect(x: 1.25, y: 1.25, width: 13, height: 9.5), xRadius: 2.4, yRadius: 2.4)
            back.lineWidth = 1.3
            back.stroke()
            let ctx = NSGraphicsContext.current!
            ctx.compositingOperation = .clear
            NSBezierPath(roundedRect: NSRect(x: 4, y: 3.6, width: 16, height: 12.4), xRadius: 3.6, yRadius: 3.6).fill()
            ctx.compositingOperation = .sourceOver
            NSBezierPath(roundedRect: NSRect(x: 5.2, y: 4.8, width: 14, height: 10.6), xRadius: 2.6, yRadius: 2.6).fill()
            ctx.compositingOperation = .clear
            let arrow = NSBezierPath()
            arrow.move(to: NSPoint(x: 8, y: 10.1)); arrow.line(to: NSPoint(x: 13.4, y: 10.1))
            arrow.move(to: NSPoint(x: 11.3, y: 7.9)); arrow.line(to: NSPoint(x: 13.5, y: 10.1)); arrow.line(to: NSPoint(x: 11.3, y: 12.3))
            arrow.move(to: NSPoint(x: 16.2, y: 7.6)); arrow.line(to: NSPoint(x: 16.2, y: 12.6))
            arrow.lineWidth = 1.3; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
            arrow.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "NimbleTab"
        return image
    }

    func applicationWillTerminate(_: Notification) { switcher.shutDown() }

    private func apply(_ t: Switcher.Trigger) {
        UserDefaults.standard.set(t.rawValue, forKey: "trigger")
        if !switcher.use(t) { NSLog("NimbleTab: shortcut is taken by another app") }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false) {
            let m = NSMenuItem(title: title, action: action, keyEquivalent: ""); m.target = self; m.state = on ? .on : .off; menu.addItem(m)
        }
        if !CGPreflightScreenCaptureAccess() { add(L("⚠️ Allow Screen Recording to see titles and previews…", "⚠️ 允许“屏幕录制”才能显示标题和预览图…"), #selector(askScreen)) }
        if !Sys.canControlAllApps() { add(L("⚠️ Allow Accessibility to switch to the exact window…", "⚠️ 允许“辅助功能”才能切到指定窗口…"), #selector(askAX)) }
        if menu.numberOfItems > 0 { menu.addItem(.separator()) }
        add(L("Switch with ⌥Tab", "用 ⌥Tab 切换"), #selector(useOption), on: switcher.trigger == .option)
        add(L("Switch with ⌘Tab (replaces the system switcher)", "用 ⌘Tab 切换（替换系统切换器）"), #selector(useCommand), on: switcher.trigger == .command)
        menu.addItem(.separator())
        add(L("Open at login", "开机自动启动"), #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        let t = switcher.openTimes.sorted()
        if !t.isEmpty { add(String(format: L("Time to open: median %.1f ms (%d times)", "打开耗时：中位数 %.1f 毫秒（%d 次）"), t[t.count / 2], t.count), nil) }
        menu.addItem(.separator())
        add(L("Quit NimbleTab", "退出 NimbleTab"), #selector(quit))
    }

    @objc private func askScreen() { CGRequestScreenCaptureAccess() }
    @objc private func askAX() { _ = Sys.canControlAllApps(ask: true) }
    @objc private func useOption() { apply(.option) }
    @objc private func useCommand() { apply(.command) }
    @objc private func toggleLogin() {
        do { SMAppService.mainApp.status == .enabled ? try SMAppService.mainApp.unregister() : try SMAppService.mainApp.register() }
        catch { NSAlert(error: error).runModal() }
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
