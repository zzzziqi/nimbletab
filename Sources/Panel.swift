import AppKit

/// Non-activating panel drawn with plain layers. It is built once and reused, and never takes
/// keyboard focus, so menus and text fields in the current app stay as they were.
final class SwitcherPanel: NSPanel {
    private final class Tile {
        let root = CALayer(), thumb = CALayer(), icon = CALayer(), bigIcon = CALayer(), title = CATextLayer(), badge = CALayer(), dash = CALayer()
        init() {
            thumb.contentsGravity = .resizeAspect
            thumb.masksToBounds = true
            for l in [icon, bigIcon] { l.contentsGravity = .resizeAspect }
            title.font = NSFont.systemFont(ofSize: 16, weight: .medium)
            title.fontSize = 16
            title.truncationMode = .end
            dash.cornerRadius = 2
            [thumb, bigIcon, icon, title, badge, dash].forEach(root.addSublayer)
        }
    }

    private final class HostView: NSView {
        var onMove: ((CGPoint?) -> Void)?, onDown: ((CGPoint) -> Void)?, onUp: ((CGPoint) -> Void)?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func updateTrackingAreas() {
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }
        override func mouseMoved(with e: NSEvent) { onMove?(convert(e.locationInWindow, from: nil)) }
        override func mouseExited(with e: NSEvent) { onMove?(nil) }
        override func mouseDragged(with e: NSEvent) { mouseMoved(with: e) }
        override func mouseDown(with e: NSEvent) { onDown?(convert(e.locationInWindow, from: nil)) }
        override func mouseUp(with e: NSEvent) { onUp?(convert(e.locationInWindow, from: nil)) }
    }

    private let buttons = TileButtons()
    private var hovered: Int?, shownWindows: [Window] = [], symbols: [String: CGImage] = [:]

    var onPick: ((Int) -> Void)?, onButton: ((Int, HotKeys.Action) -> Void)?
    private let host = HostView(), blur = NSVisualEffectView(), content = CALayer(), highlight = CALayer(), hover = CALayer()
    private var pool: [Tile] = [], frames: [CGRect] = [], indexByID: [CGWindowID: Int] = [:]
    private let padding: CGFloat = 30, inset: CGFloat = 11, titleHeight: CGFloat = 33, gap: CGFloat = 3, iconSide: CGFloat = 26
    private(set) var thumbPixelHeight = 300

    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 400, height: 200), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false

        let radius: CGFloat = 26
        blur.material = .hudWindow
        blur.state = .active
        blur.blendingMode = .behindWindow
        let mask = NSImage(size: CGSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { r in
            NSColor.black.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill(); return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        blur.maskImage = mask
        contentView = blur
        host.autoresizingMask = [.width, .height]
        host.frame = blur.bounds
        host.wantsLayer = true
        blur.addSubview(host)
        content.isGeometryFlipped = false
        host.layer?.addSublayer(content)
        highlight.borderWidth = 3
        highlight.cornerRadius = 14
        // Selected (where letting go leads) and hovered (what the round buttons act on) are separate and can be two tiles.
        hover.cornerRadius = 14
        content.addSublayer(hover)
        content.addSublayer(highlight)
        content.addSublayer(buttons.layer)
        host.onMove = { [weak self] p in
            guard let self else { return }
            hovered = p.flatMap(hit)
            placeButtons(pointer: p)
        }
        host.onDown = { [weak self] p in
            guard let self, let i = hit(p) else { return }
            hovered = i
            placeButtons(pointer: p)
            if !buttons.press(at: p) { onPick?(i) }
        }
        host.onUp = { [weak self] p in
            guard let self, let i = hovered, let action = buttons.release(at: p) else { return }
            onButton?(i, action)
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private func buttonPlaces(for i: Int) -> [(index: Int, frame: CGRect)] {
        guard shownWindows.indices.contains(i), pool.indices.contains(i) else { return [] }
        let f = frames[i], isApp = shownWindows[i].isApp, area = f.insetBy(dx: inset, dy: inset)
        let picture = isApp || pool[i].thumb.contents == nil ? CGRect(x: area.minX, y: area.minY + titleHeight, width: area.width, height: area.height - titleHeight)
            : pool[i].thumb.frame.offsetBy(dx: f.minX, dy: f.minY)
        return TileButtons.places(tile: area, picture: picture, isApp: isApp)
    }

    /// Where a button is on screen, in global top-left coordinates. For the self-test.
    func buttonCenter(_ action: HotKeys.Action, on i: Int) -> CGPoint? {
        guard let p = TileButtons.center(of: action, in: buttonPlaces(for: i)) else { return nil }
        return CGPoint(x: frame.minX + p.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - frame.maxY + p.y)
    }

    #if SELFTEST
    /// Acts as if the pointer were there, in the panel's own coordinates.
    func pretend(pointer p: CGPoint?) { host.onMove?(p) }
    func pretendPress(at p: CGPoint, down: Bool) { down ? host.onDown?(p) : host.onUp?(p) }
    func inPanel(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - frame.minX, y: p.y - (NSScreen.screens.first?.frame.maxY ?? 0) + frame.maxY) }
    func tileCenter(_ i: Int) -> CGPoint { CGPoint(x: frames[i].midX, y: frames[i].midY) }
    #endif

    private func placeButtons(pointer: CGPoint?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hover.isHidden = hovered == nil
        if let i = hovered, frames.indices.contains(i) { hover.frame = frames[i] }
        CATransaction.commit()
        guard let i = hovered, shownWindows.indices.contains(i) else { return buttons.hide() }
        buttons.show(buttonPlaces(for: i), tile: frames[i].insetBy(dx: inset, dy: inset), mark: shownWindows[i].mark, scale: backingScaleFactor, pointer: pointer)
    }

    /// A system symbol centred in a square of `side` points, drawn once at 2x and kept.
    private func symbol(_ name: String, size: CGFloat, side: CGFloat, color: NSColor) -> CGImage? {
        let key = "\(name) \(size) \(side) \(color.hash)"
        if let known = symbols[key] { return known }
        let style = NSImage.SymbolConfiguration(pointSize: size, weight: .bold).applying(.init(paletteColors: [color]))
        guard let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(style),
              let ctx = CGContext(data: nil, width: Int(side * 2), height: Int(side * 2), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: 2, y: 2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        glyph.draw(in: CGRect(x: (side - glyph.size.width) / 2, y: (side - glyph.size.height) / 2, width: glyph.size.width, height: glyph.size.height))
        NSGraphicsContext.restoreGraphicsState()
        symbols[key] = ctx.makeImage()
        return symbols[key]
    }

    private func hit(_ p: CGPoint) -> Int? { frames.firstIndex { $0.contains(p) } }

    func present(_ windows: [Window], selected: Int, on screen: NSScreen, app: (pid_t) -> AppInfo, largeIcon: (pid_t) -> CGImage?, thumb: (CGWindowID) -> CGImage?) {
        let scale = screen.backingScaleFactor
        shownWindows = windows
        let size = arrange(windows, in: screen.frame.size, scale: scale)
        var text = NSColor.labelColor.cgColor, badgeColor = NSColor.black
        effectiveAppearance.performAsCurrentDrawingAppearance {   // follows light/dark and the accent colour
            text = NSColor.labelColor.cgColor
            badgeColor = NSColor.labelColor.usingColorSpace(.sRGB) ?? .black
            hover.backgroundColor = NSColor.labelColor.withAlphaComponent(0.1).cgColor
            highlight.borderColor = NSColor.controlAccentColor.cgColor
            highlight.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.25).cgColor
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.frame = CGRect(origin: .zero, size: size)
        while pool.count < windows.count { let t = Tile(); pool.append(t); content.addSublayer(t.root) }
        indexByID.removeAll(keepingCapacity: true)
        for (i, tile) in pool.enumerated() {
            guard i < windows.count else { tile.root.isHidden = true; tile.thumb.contents = nil; continue }
            let w = windows[i], f = frames[i], info = app(w.pid)
            indexByID[w.id] = i
            tile.root.isHidden = false
            tile.root.frame = f
            tile.title.contentsScale = scale
            let name = w.title.isEmpty ? info.name : w.title
            if tile.title.string as? String != name { tile.title.string = name }
            tile.title.foregroundColor = text
            let area = CGRect(x: inset, y: inset + titleHeight, width: f.width - inset * 2, height: f.height - inset * 2 - titleHeight)
            // Never larger than life: a small window stays small instead of turning into a blurry poster.
            let fit = min(area.width / max(1, w.frame.width), area.height / max(1, w.frame.height), 1)
            let shown = w.isApp ? CGSize(width: area.height, height: area.height) : CGSize(width: w.frame.width * fit, height: w.frame.height * fit)
            tile.thumb.frame = CGRect(x: area.midX - shown.width / 2, y: area.midY - shown.height / 2, width: shown.width, height: shown.height).integral
            tile.icon.frame = CGRect(x: inset, y: inset, width: iconSide, height: iconSide)
            tile.icon.contents = info.icon
            tile.title.frame = CGRect(x: inset + iconSide + 6, y: inset + 3, width: max(0, f.width - inset * 2 - iconSide - 6 - (w.mark == .none ? 0 : 26)), height: 21)
            tile.badge.isHidden = w.mark == .none
            if w.mark != .none {
                tile.badge.contentsGravity = .resize
                tile.badge.contents = symbol(w.mark == .hidden ? "circle.slash" : "minus.circle", size: 14, side: 20, color: badgeColor)
                tile.badge.frame = CGRect(x: f.width - inset - 20, y: inset + 3, width: 20, height: 20)
            }
            tile.dash.isHidden = !w.isApp
            tile.dash.backgroundColor = text
            tile.dash.opacity = 0.6
            tile.dash.frame = CGRect(x: area.midX - 6, y: area.maxY + 4, width: 12, height: 4)

            let image = w.isApp ? nil : thumb(w.id)
            tile.thumb.contents = image
            tile.thumb.cornerRadius = 6
            // Icons carry an empty margin of about a tenth on each side; enlarge them so the artwork itself fills the tile.
            let waiting = w.onScreen && !w.isApp, side = waiting ? min(64, area.height * 0.6) : min(area.height, area.width) * 1.18
            tile.bigIcon.frame = CGRect(x: area.midX - side / 2, y: area.midY - side / 2, width: side, height: side)
            tile.bigIcon.contents = waiting ? info.icon : largeIcon(w.pid)
            tile.bigIcon.isHidden = image != nil
        }
        if frames.indices.contains(selected) { highlight.frame = frames[selected] }
        CATransaction.commit()
        let v = screen.visibleFrame
        setFrame(CGRect(x: (v.midX - size.width / 2).rounded(), y: (v.midY - size.height / 2).rounded(), width: size.width, height: size.height), display: false)
        orderFrontRegardless()
        if hovered != nil {   // the list changed under a resting pointer
            let p = host.convert(convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
            hovered = hit(p)
            placeButtons(pointer: p)
        }
        CATransaction.flush()
    }

    func select(_ i: Int) {
        guard frames.indices.contains(i) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlight.frame = frames[i]
        CATransaction.commit()
        CATransaction.flush()
    }

    func update(_ id: CGWindowID, _ image: CGImage) {
        guard let i = indexByID[id], pool.indices.contains(i) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pool[i].thumb.contents = image
        pool[i].bigIcon.isHidden = true
        CATransaction.commit()
    }

    func dismiss() {
        orderOut(nil)
        hovered = nil
        placeButtons(pointer: nil)
    }

    /// Index of the tile directly above or below, for the arrow keys.
    func neighbor(of i: Int, down: Bool) -> Int {
        guard frames.indices.contains(i) else { return i }
        let here = frames[i]
        let rows = frames.enumerated().filter { down ? $0.element.minY >= here.maxY : $0.element.maxY <= here.minY }
        let best = rows.min { a, b in
            let da = abs(a.element.midY - here.midY) * 10 + abs(a.element.midX - here.midX)
            let db = abs(b.element.midY - here.midY) * 10 + abs(b.element.midX - here.midX)
            return da < db
        }
        return best?.offset ?? i
    }

    /// Up to 80% of the screen's height. Tiles are sized for three rows; only more windows than that make them smaller.
    private func arrange(_ windows: [Window], in screen: CGSize, scale: CGFloat) -> CGSize {
        let maxW = screen.width * 0.86 - padding * 2, maxH = screen.height * 0.8 - padding * 2
        for target in 3... {
            let tileH = ((maxH - gap * CGFloat(target - 1)) / CGFloat(target)).rounded(.down)
            let h = tileH - titleHeight - inset * 2
            let narrowest = (maxW * 0.12).rounded(), widest = (maxW * 0.3).rounded()
            var rows: [[CGFloat]] = [[]], used: CGFloat = 0
            for w in windows {
                let tw = min(max((h * w.frame.width / max(1, w.frame.height)).rounded() + inset * 2, narrowest), widest)
                if used + tw > maxW, !rows[rows.count - 1].isEmpty { rows.append([]); used = 0 }
                rows[rows.count - 1].append(tw)
                used += tw + gap
            }
            if rows.count > target, h > 60 { continue }
            let widths = rows.map { $0.reduce(0, +) + gap * CGFloat(max(0, $0.count - 1)) }
            let full = max(220, widths.max() ?? 0)
            frames.removeAll(keepingCapacity: true)
            var y = padding
            for (r, row) in rows.enumerated() {
                var x = padding + ((full - widths[r]) / 2).rounded()
                for tw in row { frames.append(CGRect(x: x, y: y, width: tw, height: tileH)); x += tw + gap }
                y += tileH + gap
            }
            thumbPixelHeight = Int(h * scale)
            return CGSize(width: full + padding * 2, height: y - gap + padding)
        }
        return .zero
    }
}
