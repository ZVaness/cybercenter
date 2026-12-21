import AppKit
import ScreenSaver
import CoreGraphics
import os
import Darwin

private let saverLog = Logger(subsystem: "com.zvaness.cybercenter.screensaver", category: "lifecycle")

/// macOS owns locking and authentication. This view only renders pixels.
@objc(CybercenterSaverView)
public final class CybercenterSaverView: ScreenSaverView {
    private var renderer: CyberRenderer?
    private var lastFrame: TimeInterval = 0
    private var started = false
    private var animationClock: DispatchSourceTimer?
    private var previewLockLayout: Bool?

    public override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        previewLockLayout = isPreview ? ProcessInfo.processInfo.environment["CYBERCENTER_PREVIEW_LOCK"] == "1" : nil
        if getuid() == 0 && ProcessInfo.processInfo.environment["CYBERCENTER_PRELOGIN"] == "1" {
            previewLockLayout = true
        }
        animationTimeInterval = 1.0 / 15.0
        // Supply a real first frame for native wallpaper snapshots, including
        // prewarmed hosts whose animation lifecycle has not started yet.
        renderer = CyberRenderer(previewLockLayout: previewLockLayout)
        renderer?.update(size: frame.size, delta: 0)
        saverLog.info("Initialized saver; preview=\(isPreview)")
    }
    public required init?(coder: NSCoder) { super.init(coder: coder) }
    public override var isOpaque: Bool { true }
    public override func startAnimation() {
        super.startAnimation()
        guard !started else { return }
        started = true
        lastFrame = ProcessInfo.processInfo.systemUptime
        if renderer == nil { renderer = CyberRenderer(previewLockLayout: previewLockLayout) }
        renderer?.update(size: bounds.size, delta: 0.07)
        needsDisplay = true
        // Protected wallpaper hosts can throttle the standard saver timer.
        // This clock is active only for the view's real animation lifecycle.
        let clock = DispatchSource.makeTimerSource(queue: .main)
        clock.schedule(deadline: .now() + animationTimeInterval, repeating: animationTimeInterval, leeway: .milliseconds(5))
        clock.setEventHandler { [weak self] in self?.animateOneFrame() }
        animationClock = clock
        clock.resume()
        saverLog.info("Started native live rendering")
    }
    public override func stopAnimation() {
        started = false
        animationClock?.cancel()
        animationClock = nil
        renderer = nil
        super.stopAnimation()
        saverLog.info("Stopped; released renderer")
    }
    public override func animateOneFrame() {
        guard started else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastFrame >= animationTimeInterval * 0.8 else { return }
        renderer?.update(size: bounds.size, delta: now - lastFrame)
        lastFrame = now
        needsDisplay = true
    }
    public override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        renderer?.draw(in: bounds)
    }
    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil && started { stopAnimation() }
    }
    deinit { animationClock?.cancel() }
}

private final class CyberRenderer {
    private var engine: UnsafeMutableRawPointer?
    private var nextAgentRead: TimeInterval = 0
    private var nextLayoutCheck: TimeInterval = 0
    private var activeLockLayout: Bool?
    private let previewLockLayout: Bool?
    private let accountHome: URL = {
        if getuid() == 0 && ProcessInfo.processInfo.environment["CYBERCENTER_PRELOGIN"] == "1",
           let home = ProcessInfo.processInfo.environment["CYBERCENTER_TELEMETRY_HOME"], home.hasPrefix("/Users/") {
            return URL(fileURLWithPath: home)
        }
        guard let record = getpwuid(getuid()), let directory = record.pointee.pw_dir else { return FileManager.default.homeDirectoryForCurrentUser }
        return URL(fileURLWithPath: String(cString: directory))
    }()
    private var agentDataAvailable: Bool?
    private var cols = 160
    private var rows = 54
    private var cellW: CGFloat = 12
    private var cellH: CGFloat = 20
    private var images: [(CGImage, CGRect)] = []
    private var colorCache: [UInt32: NSColor] = [:]
    private var attributes: [UInt64: [NSAttributedString.Key: Any]] = [:]
    private var fontSize: CGFloat = 0
    private var cellText: [String] = []
    private var foreground: [UInt32] = []
    private var background: [UInt32] = []
    private var bold: [Bool] = []

    init(previewLockLayout: Bool? = nil) {
        self.previewLockLayout = previewLockLayout
        engine = cc_saver_create()
    }
    deinit { if let engine { cc_saver_destroy(engine) } }
    func update(size: CGSize, delta: TimeInterval) {
        guard let engine, size.width > 0, size.height > 0 else { return }
        let uptime = ProcessInfo.processInfo.systemUptime
        if uptime >= nextLayoutCheck {
            nextLayoutCheck = uptime + 0.5
            let locked = previewLockLayout ?? currentSessionLocked()
            cc_saver_set_lock_layout(engine, locked)
            if activeLockLayout != locked {
                saverLog.info("Lock-screen composition active: \(locked)")
                activeLockLayout = locked
            }
        }
        if uptime >= nextAgentRead {
            nextAgentRead = uptime + 5
            // The producer uses the user's normal home, while the system host
            // may report its sandbox container as Foundation's home directory.
            let file = accountHome.appendingPathComponent("Library/Application Support/CybercenterSaver/agents.json")
            if let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
               let bytes = attrs[.size] as? NSNumber, bytes.intValue <= 65536,
               let data = try? Data(contentsOf: file) {
                let accepted = data.withUnsafeBytes { raw in cc_saver_set_agents_json(engine, raw.bindMemory(to: UInt8.self).baseAddress, data.count) }
                if agentDataAvailable != accepted { saverLog.info("Aggregate agent snapshot readable: \(accepted)"); agentDataAvailable = accepted }
            } else {
                _ = cc_saver_set_agents_json(engine, nil, 0)
                if agentDataAvailable != false { saverLog.info("Aggregate agent snapshot unavailable to this host"); agentDataAvailable = false }
            }
        }
        cols = 160
        rows = max(48, min(80, Int(160 * size.height / size.width / 1.8)))
        cellW = size.width / CGFloat(cols)
        cellH = size.height / CGFloat(rows)
        let cw = UInt16(max(6, min(32, cellW.rounded())))
        let ch = UInt16(max(12, min(64, cellH.rounded())))
        guard cc_saver_frame(engine, UInt16(cols), UInt16(rows), cw, ch, delta) else { return }
        var count = 0
        guard let cells = cc_saver_cells(engine, &count), count == cols * rows else { return }
        cellText.removeAll(keepingCapacity: true)
        foreground.removeAll(keepingCapacity: true)
        background.removeAll(keepingCapacity: true)
        bold.removeAll(keepingCapacity: true)
        for index in 0..<count {
            var cell = cells[index]
            cellText.append(withUnsafePointer(to: &cell.text) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: 32) { String(cString: $0) }
            })
            foreground.append(cell.fg)
            background.append(cell.bg)
            bold.append(cell.bold != 0)
        }
        images.removeAll(keepingCapacity: true)
        cc_saver_layers(Unmanaged.passUnretained(self).toOpaque()) { context, x, y, cols, rows, width, height, pixels in
            guard let context, let pixels, width > 0, height > 0 else { return }
            let target = Unmanaged<CyberRenderer>.fromOpaque(context).takeUnretainedValue()
            // Copy before the Rust layer is reused by the next animation frame.
            let data = Data(bytes: pixels, count: width * height * 4)
            guard let provider = CGDataProvider(data: data as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8,
                    bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return }
            target.images.append((image, CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(cols), height: CGFloat(rows))))
        }
    }
    private func currentSessionLocked() -> Bool {
        if let values = CGSessionCopyCurrentDictionary() as? [String: Any],
           let uid = values[kCGSessionUserIDKey as String] as? NSNumber, uid.uint32Value == getuid() {
            if values["CGSSessionScreenIsLocked"] as? Bool == true { return true }
            if values[kCGSessionOnConsoleKey as String] as? Bool == false { return false }
        }
        // A protected host may not receive the CG session dictionary. The
        // per-user agent writes this marker only after a confirmed own lock.
        let file = accountHome.appendingPathComponent("Library/Application Support/CybercenterSaver/lockscreen-status.json")
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let size = attributes[.size] as? NSNumber, size.intValue <= 4096,
              let data = try? Data(contentsOf: file),
              let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return value["state"] as? String == "native-locked-presentation-acquired"
    }
    private func color(_ rgb: UInt32) -> NSColor {
        if let cached = colorCache[rgb] { return cached }
        if colorCache.count > 4096 { colorCache.removeAll(keepingCapacity: true) }
        let c = NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
        colorCache[rgb] = c
        return c
    }
    private func style(_ rgb: UInt32, _ isBold: Bool) -> [NSAttributedString.Key: Any] {
        let key = UInt64(rgb) | (isBold ? (1 << 32) : 0)
        if let a = attributes[key] { return a }
        if attributes.count > 4096 { attributes.removeAll(keepingCapacity: true) }
        let a: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: isBold ? .semibold : .regular), .foregroundColor: color(rgb), .ligature: 0]
        attributes[key] = a
        return a
    }
    func draw(in bounds: CGRect) {
        guard cellText.count == cols * rows, let context = NSGraphicsContext.current?.cgContext else { return }
        let newSize = cellH * 0.72
        if abs(newSize - fontSize) > 0.01 { fontSize = newSize; attributes.removeAll() }
        func rect(_ x: Int, _ y: Int, _ width: Int = 1) -> CGRect {
            CGRect(x: bounds.minX + CGFloat(x) * cellW, y: bounds.maxY - CGFloat(y + 1) * cellH, width: CGFloat(width) * cellW, height: cellH)
        }
        // Match terminal compositing: backgrounds, original RGBA layers, text.
        for y in 0..<rows {
            var x = 0
            while x < cols {
                let c = background[y * cols + x]
                var end = x + 1
                while end < cols && background[y * cols + end] == c { end += 1 }
                color(c).setFill()
                rect(x, y, end - x).fill()
                x = end
            }
        }
        context.interpolationQuality = .high
        for (image, area) in images {
            let r = CGRect(x: bounds.minX + area.minX * cellW,
                y: bounds.maxY - area.maxY * cellH, width: area.width * cellW, height: area.height * cellH)
            context.draw(image, in: r)
        }
        for y in 0..<rows {
            for x in 0..<cols {
                let i = y * cols + x
                let text = cellText[i]
                if text.isEmpty || text == " " { continue }
                let r = rect(x, y)
                let a = style(foreground[i], bold[i])
                let s = text as NSString
                let size = s.size(withAttributes: a)
                s.draw(at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2), withAttributes: a)
            }
        }
        if activeLockLayout == true { softenLockCenter(context: context, bounds: bounds) }
    }

    private func softenLockCenter(context: CGContext, bounds: CGRect) {
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: bounds)
        let space = CGColorSpaceCreateDeviceRGB()
        let locations: [CGFloat] = [0, 0.18, 0.82, 1]
        let start = CGPoint(x: bounds.minX + bounds.width * 0.24, y: bounds.midY)
        let end = CGPoint(x: bounds.minX + bounds.width * 0.76, y: bounds.midY)
        // Saturation compositing preserves all text and pixel panels while
        // neutralizing their colors through a feathered central band.
        let neutral = [0.0, 1.0, 1.0, 0.0].map { alpha in
            CGColor(colorSpace: space, components: [0.5, 0.5, 0.5, CGFloat(alpha)])!
        }
        if let gradient = CGGradient(colorsSpace: space, colors: neutral as CFArray, locations: locations) {
            context.setBlendMode(.saturation)
            context.drawLinearGradient(gradient, start: start, end: end, options: [])
        }
        let shade = [0.0, 0.25, 0.25, 0.0].map { alpha in
            CGColor(colorSpace: space, components: [0, 0, 0, CGFloat(alpha)])!
        }
        if let gradient = CGGradient(colorsSpace: space, colors: shade as CFArray, locations: locations) {
            context.setBlendMode(.normal)
            context.drawLinearGradient(gradient, start: start, end: end, options: [])
        }
    }
}
