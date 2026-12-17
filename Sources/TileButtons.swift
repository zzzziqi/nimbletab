import AppKit

/// The four round buttons on the tile under the pointer: they grow under it, sink while pressed, and say what they do.
/// Layers only; the panel owns the mouse and asks which button a point belongs to.
final class TileButtons {
    typealias Action = HotKeys.Action

    private struct Spec {
        let action: Action, key: String, symbol: String, name: String
        let undoSymbol: String, undoName: String     // when the window is already minimized or hidden
        let top: NSColor, bottom: NSColor, glyph: NSColor, size: CGFloat
    }
    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    private static let specs = [
        Spec(action: .quitApp, key: "Q", symbol: "power", name: L("Quit app", "退出应用"), undoSymbol: "power", undoName: L("Quit app", "退出应用"),
             top: rgb(0.62, 0.63, 0.66), bottom: rgb(0.42, 0.43, 0.46), glyph: .white, size: 12.5),
        Spec(action: .closeWindow, key: "W", symbol: "xmark", name: L("Close window", "关闭窗口"), undoSymbol: "xmark", undoName: L("Close window", "关闭窗口"),
             top: rgb(1.00, 0.45, 0.40), bottom: rgb(0.91, 0.24, 0.21), glyph: .white, size: 11.5),
        Spec(action: .minimize, key: "M", symbol: "minus", name: L("Minimize", "最小化"), undoSymbol: "plus", undoName: L("Restore", "还原窗口"),
             top: rgb(1.00, 0.83, 0.33), bottom: rgb(0.97, 0.68, 0.10), glyph: rgb(0.36, 0.22, 0.00), size: 12.5),
        Spec(action: .hideApp, key: "H", symbol: "eye.slash", name: L("Hide app", "隐藏应用"), undoSymbol: "eye", undoName: L("Show app", "显示应用"),
             top: rgb(0.40, 0.69, 1.00), bottom: rgb(0.08, 0.45, 0.96), glyph: .white, size: 11)]

    static let side: CGFloat = 24, gap: CGFloat = 8, margin: CGFloat = 6

    let layer = CALayer()
    private let tray = CALayer(), label = CALayer(), text = CATextLayer()
    private let discs = specs.map { _ in CALayer() }
    private var places: [(index: Int, frame: CGRect)] = [], bounds = CGRect.zero, mark = Window.Mark.none
    private(set) var hot: Action?, pressed: Action?
    private var images: [String: CGImage] = [:], showsHand = false

    init() {
        layer.zPosition = 10
        layer.isHidden = true
        tray.backgroundColor = NSColor.black.withAlphaComponent(0.5).cgColor
        tray.cornerRadius = Self.side / 2 + Self.margin
        tray.cornerCurve = .continuous
        label.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
        label.cornerRadius = 7
        label.cornerCurve = .continuous
        label.opacity = 0
        text.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        text.fontSize = 12
        text.foregroundColor = NSColor.white.cgColor
        label.addSublayer(text)
        for d in discs {
            d.shadowColor = NSColor.black.cgColor
            d.shadowOffset = CGSize(width: 0, height: 1)
            d.shadowRadius = 3
            d.shadowOpacity = 0
        }
        ([tray] + discs + [label]).forEach(layer.addSublayer)
    }

    /// Lays the buttons out in a tile. An app without windows can only be quit or hidden.
    static func places(tile: CGRect, picture: CGRect, isApp: Bool) -> [(index: Int, frame: CGRect)] {
        let offered = specs.indices.filter { !isApp || specs[$0].action == .quitApp || specs[$0].action == .hideApp }
        let width = CGFloat(offered.count) * (side + gap) - gap + margin * 2
        let x = max(tile.minX, min(picture.minX + 8, tile.maxX - width)) + margin, y = picture.minY + 8 + margin
        return offered.enumerated().map { ($1, CGRect(x: x + CGFloat($0) * (side + gap), y: y, width: side, height: side)) }
    }

    static func center(of action: Action, in places: [(index: Int, frame: CGRect)]) -> CGPoint? {
        places.first { specs[$0.index].action == action }.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
    }

    /// Generous on purpose: the gaps between buttons belong to the nearest one, so there are no dead spots.
    func action(at p: CGPoint) -> Action? {
        places.first { $0.frame.insetBy(dx: -Self.gap / 2, dy: -Self.margin).contains(p) }.map { Self.specs[$0.index].action }
    }

    func show(_ places: [(index: Int, frame: CGRect)], tile: CGRect, mark: Window.Mark, scale: CGFloat, pointer: CGPoint?) {
        guard let first = places.first, let last = places.last else { return hide() }
        let moved = layer.isHidden || bounds != tile || self.mark != mark || self.places.map(\.frame) != places.map(\.frame)
        self.places = places; bounds = tile; self.mark = mark
        if moved {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.isHidden = false
            tray.frame = first.frame.union(last.frame).insetBy(dx: -Self.margin, dy: -Self.margin)
            text.contentsScale = scale
            for (i, d) in discs.enumerated() {
                guard let place = places.first(where: { $0.index == i }) else { d.isHidden = true; continue }
                d.isHidden = false
                d.bounds = CGRect(origin: .zero, size: place.frame.size)
                d.position = CGPoint(x: place.frame.midX, y: place.frame.midY)
                d.contents = image(Self.specs[i], undo: undoes(i))
            }
            hot = nil
            pressed = nil
            restyle()
            CATransaction.commit()
        }
        point(at: pointer)
    }

    func hide() {
        guard !layer.isHidden else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.isHidden = true
        hot = nil
        pressed = nil
        places = []
        restyle()
        CATransaction.commit()
        hand(false)
    }

    func point(at p: CGPoint?) {
        let now = p.flatMap(action)
        hand(now != nil)
        guard now != hot else { return }
        hot = now
        animate()
    }

    /// Returns true when the press belongs to a button. Nothing happens until the release, so sliding off cancels it.
    func press(at p: CGPoint) -> Bool {
        point(at: p)
        pressed = hot
        if pressed != nil { animate() }
        return pressed != nil
    }

    func release(at p: CGPoint) -> Action? {
        guard let was = pressed else { return nil }
        pressed = nil
        point(at: p)
        animate()
        return hot == was ? was : nil
    }

    private func undoes(_ i: Int) -> Bool {
        (Self.specs[i].action == .minimize && mark == .minimized) || (Self.specs[i].action == .hideApp && mark == .hidden)
    }

    private func animate() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.13)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        restyle()
        CATransaction.commit()
    }

    private func restyle() {
        for (i, d) in discs.enumerated() {
            let action = Self.specs[i].action, isHot = action == hot, isDown = isHot && action == pressed
            let size: CGFloat = isDown ? 0.94 : isHot ? 1.18 : 1
            d.transform = CATransform3DMakeScale(size, size, 1)
            d.opacity = isDown ? 0.8 : hot == nil || isHot ? 1 : 0.82
            d.shadowOpacity = isHot && !isDown ? 0.45 : 0
            d.zPosition = isHot ? 1 : 0
        }
        guard let hot, let place = places.first(where: { Self.specs[$0.index].action == hot }) else { label.opacity = 0; return }
        let spec = Self.specs[place.index], words = "\(undoes(place.index) ? spec.undoName : spec.name)  \(spec.key)"
        let width = ceil((words as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]).width) + 1
        // The label jumps to its button and only fades: a box sliding along under the pointer would be a distraction.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        text.string = words
        text.frame = CGRect(x: 8, y: 4, width: width, height: 16)
        let x = max(bounds.minX, min(place.frame.midX - width / 2 - 8, bounds.maxX - width - 16))
        label.frame = CGRect(x: x.rounded(), y: tray.frame.maxY + 6, width: width + 16, height: 24)
        CATransaction.commit()
        label.opacity = 1
    }

    private func hand(_ on: Bool) {
        if on {
            Sys.allowCursorFromBackground()
            NSCursor.pointingHand.set()   // on every move: the app underneath may have set its own meanwhile
        } else if showsHand {
            NSCursor.arrow.set()
        }
        showsHand = on
    }

    /// One disc with its symbol, drawn once at 3x so it stays sharp when it grows.
    private func image(_ spec: Spec, undo: Bool) -> CGImage? {
        let name = undo ? spec.undoSymbol : spec.symbol
        if let known = images[name] { return known }
        let style = NSImage.SymbolConfiguration(pointSize: spec.size, weight: .bold).applying(.init(paletteColors: [spec.glyph]))
        let side = Self.side, pixels = Int(side * 3)
        guard let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(style),
              let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: 3, y: 3)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let disc = NSBezierPath(ovalIn: CGRect(x: 0.5, y: 0.5, width: side - 1, height: side - 1))
        NSGradient(starting: spec.top, ending: spec.bottom)?.draw(in: disc, angle: -90)
        NSColor.white.withAlphaComponent(0.28).setStroke()
        disc.lineWidth = 1
        disc.stroke()
        glyph.draw(in: CGRect(x: (side - glyph.size.width) / 2, y: (side - glyph.size.height) / 2, width: glyph.size.width, height: glyph.size.height))
        NSGraphicsContext.restoreGraphicsState()
        images[name] = ctx.makeImage()
        return images[name]
    }
}
