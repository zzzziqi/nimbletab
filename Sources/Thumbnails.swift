import AppKit

/// Captures only while the switcher is open, only windows that are on screen at that moment.
/// Never touching off-screen windows matters: capturing a dialog before it has appeared is what
/// makes macOS 27 show it blank.
final class Thumbnails {
    private var cache: [CGWindowID: (image: CGImage, time: UInt64)] = [:]   // main thread only
    private let queue = DispatchQueue(label: "nimbletab.capture", qos: .userInteractive)
    private let lock = NSLock()
    private var generation = 0
    private(set) var captureCount = 0

    func cached(_ id: CGWindowID) -> CGImage? { cache[id]?.image }
    var cachedBytes: Int { cache.values.reduce(0) { $0 + $1.image.bytesPerRow * $1.image.height } }

    func refresh(_ windows: [Window], pixelHeight: Int, each: @escaping (CGWindowID, CGImage) -> Void) {
        let token = bump()
        let alive = Set(windows.map(\.id))
        cache = cache.filter { alive.contains($0.key) }
        let now = DispatchTime.now().uptimeNanoseconds
        let due = windows.filter { $0.onScreen && now - (cache[$0.id]?.time ?? 0) > 1_000_000_000 }
        queue.async { [weak self] in
            for w in due {
                guard let self, self.isCurrent(token) else { return }
                autoreleasepool {
                    guard Self.isOnScreen(w.id), let full = Sys.capture(w.id), let small = Self.shrink(full, toHeight: pixelHeight) else { return }
                    DispatchQueue.main.async {
                        self.captureCount += 1
                        self.cache[w.id] = (small, DispatchTime.now().uptimeNanoseconds)
                        if self.isCurrent(token) { each(w.id, small) }
                    }
                }
            }
        }
    }

    func stop() { _ = bump() }

    private func bump() -> Int { lock.lock(); defer { lock.unlock() }; generation += 1; return generation }
    private func isCurrent(_ t: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return t == generation }

    private static func isOnScreen(_ id: CGWindowID) -> Bool {
        let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[CFString: Any]]
        return info?.first?[kCGWindowIsOnscreen] as? Bool == true
    }

    private static func shrink(_ image: CGImage, toHeight target: Int) -> CGImage? {
        let scale = min(1, Double(target) / Double(max(1, image.height)))
        let w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }
}
