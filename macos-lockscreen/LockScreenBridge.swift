import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import OSLog
@preconcurrency import Wallpaper

// This uses the system's protected wallpaper surface, never a fake login UI.
// Private interfaces are isolated here and probed before any activation.
@MainActor
final class LockScreenBridge {
    static let logger = Logger(subsystem: "com.zvaness.cybercenter.lockscreen", category: "bridge")
    private var display: WallpaperDisplayAssertion?
    private var presentation: WallpaperPresentationModeAssertion?
    private var warmWindow: NSWindow?
    private var serviceTimer: Timer?
    private var telemetryClock: DispatchSourceTimer?
    private var busy = false
    private var lockedSurface = false
    private var lastAttempt = Date.distantPast
    private var lastStatus = "starting"
    private var workspaceObservers: [NSObjectProtocol] = []
    private let routes = LockScreenRoutes()
    private let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/CybercenterSaver")

    nonisolated static let frameworkPaths = [
        "/System/Library/PrivateFrameworks/Wallpaper.framework/Wallpaper",
        "/System/Library/PrivateFrameworks/WallpaperTypes.framework/WallpaperTypes"
    ]
    nonisolated static let symbols = [
        "$s9Wallpaper0A16DisplayAssertionCMa",
        "$s9Wallpaper0A17DisplayAttributesV11screenSaverACvgZ",
        "$s9Wallpaper0A16DisplayAssertionC9displayID10attributesACs6UInt32V_AA0aB10AttributesVtYaKcfC",
        "$s9Wallpaper0A25PresentationModeAssertionC08takeIdleD007displayD0ACXDAA0a7DisplayD0C_tYaKFZ",
        "$s9Wallpaper0A25PresentationModeAssertionC010takeLockedD007displayD0ACXDAA0a7DisplayD0C_tYaKFZ"
    ]
    nonisolated static func probe() -> Bool {
        let handles = frameworkPaths.compactMap { dlopen($0, RTLD_NOW | RTLD_LOCAL) }
        guard handles.count == frameworkPaths.count else { return false }
        return symbols.allSatisfy { symbol in handles.contains { dlsym($0, symbol) != nil } }
    }

    // Unknown or background-session state is never interpreted as an unlock.
    nonisolated static func session() -> (onConsole: Bool, locked: Bool)? {
        guard let values = CGSessionCopyCurrentDictionary() as? [String: Any],
              let uid = values[kCGSessionUserIDKey as String] as? NSNumber,
              uid.uint32Value == getuid(),
              let onConsole = values[kCGSessionOnConsoleKey as String] as? Bool else { return nil }
        return (onConsole, (values["CGSSessionScreenIsLocked"] as? Bool) ?? false)
    }

    @_optimize(none)
    private func makeDisplay() async throws -> WallpaperDisplayAssertion {
        try await WallpaperDisplayAssertion(displayID: CGMainDisplayID(), attributes: .screenSaver)
    }

    func prewarm() async throws {
        guard Self.probe() else { throw BridgeError.unsupported }
        let next = try await makeDisplay()
        let mode = try await WallpaperPresentationModeAssertion.takeIdleAssertion(displayAssertion: next)
        display = next
        presentation = mode
        Self.logger.notice("Prepared native wallpaper surface without locking or changing descriptors")
    }

    func startWatching() throws {
        guard getuid() != 0 else { throw BridgeError.wrongSession }
        guard Self.probe(), Self.startSaverFunction != nil else { throw BridgeError.unsupported }
        try routes.validateSaver()
        writeStatus("waiting-for-octa-console")
        let telemetry = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        telemetry.schedule(deadline: .now(), repeating: .seconds(15), leeway: .seconds(2))
        telemetry.setEventHandler {
            do { try AgentTelemetry.publish() }
            catch { Self.logger.error("Agent telemetry unavailable: \(error.localizedDescription, privacy: .public)") }
        }
        telemetryClock = telemetry
        telemetry.resume()
        serviceTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.reconcile() }
        }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.rebindAfterWake() }
        })
        Self.logger.notice("Started per-user lock screen service")
    }

    private func rebindAfterWake() {
        lockedSurface = false
        presentation = nil
        display = nil
        warmWindow?.orderOut(nil)
        warmWindow = nil
        lastAttempt = .distantPast
        // The next reconcile re-checks the current UID, console and lock state.
    }

    private func reconcile() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        guard let current = Self.session() else { writeStatus("session-state-unknown"); return }
        do {
            if !current.onConsole || !current.locked {
                lockedSurface = false
                presentation = nil
                display = nil
                warmWindow?.orderOut(nil)
                warmWindow = nil
                if routes.hasJournal {
                    try await routes.restoreOwnedDesktop()
                    Self.logger.notice("Restored own desktop after lock or session departure")
                }
                writeStatus(current.onConsole ? "armed-for-lock" : "waiting-for-octa-console")
                return
            }
            guard !lockedSurface, Date().timeIntervalSince(lastAttempt) >= 5 else { return }
            lastAttempt = Date()
            try await routes.promoteForConfirmedLock()
            guard Self.confirmedLocked() else { return }
            let next = try await makeDisplay()
            guard Self.confirmedLocked() else { return }
            let mode = try await WallpaperPresentationModeAssertion.takeLockedAssertion(displayAssertion: next)
            guard Self.confirmedLocked() else { return }
            display = next
            presentation = mode
            // Retain the host layer without presenting an application window.
            let window = NSWindow(contentRect: NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080), styleMask: .borderless, backing: .buffered, defer: false)
            window.alphaValue = 0
            window.contentView?.wantsLayer = true
            window.contentView?.layer?.addSublayer(next.layer)
            warmWindow = window
            guard Self.confirmedLocked(), let start = Self.startSaverFunction else { return }
            let result = start()
            guard result == 0 else { throw BridgeError.presentationFailed(result) }
            lockedSurface = true
            writeStatus("native-locked-presentation-acquired")
            Self.logger.notice("Native locked wallpaper asserted; system retains authentication controls")
        } catch {
            writeStatus("retrying: " + error.localizedDescription)
            Self.logger.error("Lock-screen integration: \(error.localizedDescription, privacy: .public)")
        }
    }

    nonisolated static func confirmedLocked() -> Bool {
        guard let state = session() else { return false }
        return state.onConsole && state.locked
    }
    private typealias StartSaver = @convention(c) () -> Int32
    private static let startSaverFunction: StartSaver? = {
        guard let framework = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW | RTLD_LOCAL),
              let symbol = dlsym(framework, "SACScreenSaverStartNow") else { return nil }
        return unsafeBitCast(symbol, to: StartSaver.self)
    }()

    private func writeStatus(_ value: String) {
        guard value != lastStatus else { return }
        lastStatus = value
        let record: [String: Any] = ["state": value, "updated": ISO8601DateFormatter().string(from: Date()), "pid": ProcessInfo.processInfo.processIdentifier]
        do {
            try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let url = support.appendingPathComponent("lockscreen-status.json")
            try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { Self.logger.error("Status write failed: \(error.localizedDescription, privacy: .public)") }
    }


}

enum BridgeError: LocalizedError {
    case unsupported, malformedStore, missingSaver, concurrentChange, wrongSession, agentUnavailable, presentationFailed(Int32)
    var errorDescription: String? {
        switch self {
        case .unsupported: return "Required private wallpaper symbols are unavailable on this macOS"
        case .malformedStore: return "Wallpaper settings cannot be read safely"
        case .missingSaver: return "The Cybercenter saver bundle is not installed for this account"
        case .concurrentChange: return "Wallpaper changed during update; no concurrent changes were overwritten"
        case .wrongSession: return "The current account is not the confirmed locked console session"
        case .agentUnavailable: return "Could not safely refresh this account's WallpaperAgent"
        case .presentationFailed(let code): return "System locked presentation returned \(code)"
        }
    }
}
