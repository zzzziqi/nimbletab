import AppKit

/// Thin wrappers over the few system entry points that have no public equivalent.
/// Every symbol is looked up at run time: if a macOS update removes one, that feature
/// degrades (icons instead of thumbnails, app-level focus) instead of failing to launch.
enum Sys {
    private static let skylight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let services = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let p = dlsym(skylight, name) ?? dlsym(services, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }

    /// A string constant that only newer systems (and SDKs) have.
    private static func constant(_ name: String) -> String? {
        dlsym(services, name).map { $0.assumingMemoryBound(to: CFString.self).pointee as String }
    }

    private typealias ConnectionFn = @convention(c) () -> UInt32
    private typealias CaptureFn = @convention(c) (UInt32, UnsafePointer<UInt32>, Int32, UInt32) -> Unmanaged<CFArray>?
    private typealias SpacesFn = @convention(c) (UInt32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias ActiveSpaceFn = @convention(c) (UInt32) -> UInt64
    private typealias PSNForPIDFn = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFrontFn = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UInt32, UInt32) -> Int32
    private typealias PostRecordFn = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> Int32
    private typealias AXWindowIDFn = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private typealias ElementFromTokenFn = @convention(c) (CFData) -> Unmanaged<AXUIElement>?
    private typealias QueryFn = @convention(c) (UInt32, CFArray, Int32) -> Unmanaged<CFTypeRef>?
    private typealias CopyResultFn = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias AdvanceFn = @convention(c) (CFTypeRef) -> Bool
    private typealias IteratorIDFn = @convention(c) (CFTypeRef) -> CGWindowID
    private typealias TagsFn = @convention(c) (CFTypeRef) -> UInt64
    private typealias ConnectionPropertyFn = @convention(c) (UInt32, UInt32, CFString, CFTypeRef) -> Int32
    private typealias SymbolicHotKeyFn = @convention(c) (Int32, Bool) -> Int32

    private static let connection: UInt32 = symbol("SLSMainConnectionID", as: ConnectionFn.self)?() ?? 0
    private static let captureFn = symbol("SLSHWCaptureWindowList", as: CaptureFn.self)
    private static let spacesFn = symbol("SLSCopySpacesForWindows", as: SpacesFn.self)
    private static let psnFn = symbol("GetProcessForPID", as: PSNForPIDFn.self)
    private static let setFrontFn = symbol("_SLPSSetFrontProcessWithOptions", as: SetFrontFn.self)
    private static let postRecordFn = symbol("SLPSPostEventRecordTo", as: PostRecordFn.self)
    private static let axWindowIDFn = symbol("_AXUIElementGetWindow", as: AXWindowIDFn.self)
    private static let elementFromTokenFn = symbol("_AXUIElementCreateWithRemoteToken", as: ElementFromTokenFn.self)
    private static let queryFn = symbol("SLSWindowQueryWindows", as: QueryFn.self)
    private static let copyResultFn = symbol("SLSWindowQueryResultCopyWindows", as: CopyResultFn.self)
    private static let advanceFn = symbol("SLSWindowIteratorAdvance", as: AdvanceFn.self)
    private static let iteratorIDFn = symbol("SLSWindowIteratorGetWindowID", as: IteratorIDFn.self)
    private static let parentFn = symbol("SLSWindowIteratorGetParentID", as: IteratorIDFn.self)
    private static let tagsFn = symbol("SLSWindowIteratorGetTags", as: TagsFn.self)
    private static let attributesFn = symbol("SLSWindowIteratorGetAttributes", as: TagsFn.self)
    private static let symbolicFn = symbol("CGSSetSymbolicHotKeyEnabled", as: SymbolicHotKeyFn.self)

    static var canCapture: Bool { captureFn != nil && CGPreflightScreenCaptureAccess() }

    /// One window's own pixels at 1x, even if other windows cover it. Takes about one display frame.
    static func capture(_ id: CGWindowID, sharp: Bool = false) -> CGImage? {
        guard let captureFn else { return nil }
        var id = id
        let ignoreClip: UInt32 = 1 << 11, nominal: UInt32 = 1 << 9, best: UInt32 = 1 << 8
        return (captureFn(connection, &id, 1, ignoreClip | (sharp ? best : nominal))?.takeRetainedValue() as? [CGImage])?.first
    }

    struct WindowState {
        var attached = false    // translate bubble, permission popover, sheet: its parent is what one switches to
        var minimized = false   // in the Dock
        var hidden = false      // its app is hidden
        var orderedIn = false   // on display on some Space, maybe not this one
        /// Many apps keep a closed window in memory. It still has a title and a Space, but none of these.
        var isClosed: Bool { !minimized && !hidden && !orderedIn }
    }

    /// One call to the window server for all of them. Windows missing from the result are unknown, not closed.
    static func inspect(_ ids: [CGWindowID]) -> [CGWindowID: WindowState] {
        guard !ids.isEmpty, let queryFn, let copyResultFn, let advanceFn, let iteratorIDFn, let parentFn, let tagsFn, let attributesFn,
              let query = queryFn(connection, ids as CFArray, Int32(ids.count))?.takeRetainedValue(),
              let iterator = copyResultFn(query)?.takeRetainedValue() else { return [:] }
        var states: [CGWindowID: WindowState] = [:]
        while advanceFn(iterator) {
            let tags = tagsFn(iterator)
            states[iteratorIDFn(iterator)] = WindowState(attached: parentFn(iterator) != 0, minimized: tags & (1 << 60) != 0,
                                                         hidden: tags & (1 << 39) != 0, orderedIn: attributesFn(iterator) & 2 != 0)
        }
        return states
    }

    /// Windows that apps created but never show belong to no Space; this tells them from real ones.
    static func belongsToSpace(_ id: CGWindowID) -> Bool {
        guard let spacesFn else { return false }
        return ((spacesFn(connection, 7, [id] as CFArray)?.takeRetainedValue() as? [UInt64])?.isEmpty == false)
    }

    /// Brings exactly one window forward, switching Space if needed, without raising the app's other windows.
    static func bringForward(_ id: CGWindowID, pid: pid_t) -> Bool {
        var psn = ProcessSerialNumber()
        guard let psnFn, let setFrontFn, psnFn(pid, &psn) == noErr else { return false }
        let userGenerated: UInt32 = 0x200
        guard setFrontFn(&psn, id, userGenerated) == 0 else { return false }
        guard let postRecordFn else { return true }
        // A synthetic press/release record addressed to the window makes it the key window.
        var record = [UInt8](repeating: 0, count: 0xf8)
        record[0x04] = 0xf8
        record[0x3a] = 0x10
        withUnsafeBytes(of: id) { for (i, b) in $0.enumerated() { record[0x3c + i] = b } }
        for i in 0x20..<0x30 { record[i] = 0xff }
        for phase: UInt8 in [1, 2] { record[0x08] = phase; _ = postRecordFn(&psn, &record) }
        return true
    }

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard let axWindowIDFn, axWindowIDFn(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    /// Apps only list their windows on the current Space. A window elsewhere (another desktop, full screen) has to be
    /// found by trying the app's element numbers, which are small integers handed out in order.
    static func elementOnAnotherSpace(_ id: CGWindowID, pid: pid_t, within seconds: Double = 0.1) -> AXUIElement? {
        guard let elementFromTokenFn else { return nil }
        let deadline = DispatchTime.now() + seconds
        var token = Data(count: 20)
        token.withUnsafeMutableBytes { $0.storeBytes(of: pid, toByteOffset: 0, as: Int32.self); $0.storeBytes(of: 0x636f_636f, toByteOffset: 8, as: Int32.self) }
        for number in UInt64(0)..<1500 {
            guard DispatchTime.now() < deadline else { return nil }
            token.withUnsafeMutableBytes { $0.storeBytes(of: number, toByteOffset: 12, as: UInt64.self) }
            guard let element = elementFromTokenFn(token as CFData)?.takeRetainedValue(), windowID(of: element) == id else { continue }
            var role: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success, role as? String == kAXWindowRole { return element }
        }
        return nil
    }

    private static let connectionPropertyFn = symbol("SLSSetConnectionProperty", as: ConnectionPropertyFn.self)
    private static let cursorFromBackground: Void = { _ = connectionPropertyFn?(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue) }()

    /// The panel never becomes the active app, and normally only the active app may change the pointer.
    static func allowCursorFromBackground() { _ = cursorFromBackground }

    private static var tookOver = false

    /// Turns the built-in ⌘Tab / ⌘⇧Tab switcher on or off for this login session.
    /// Only ever turns back on what this process turned off: another switcher may be the one that replaced it.
    static func setSystemSwitcher(enabled: Bool) {
        guard enabled != !tookOver else { return }
        tookOver = !enabled
        _ = symbolicFn?(1, enabled)
        _ = symbolicFn?(2, enabled)
    }

    /// Trusted for every app. From macOS 27.3 plain AXIsProcessTrusted also says yes when only some apps were allowed.
    static func canControlAllApps(ask: Bool = false) -> Bool {
        var options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: ask]
        if let target = constant("kAXTrustedCheckOptionTargetBundleIdentifier"), let all = constant("kAXTrustedCheckTargetAllApplications") { options[target] = all }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}
