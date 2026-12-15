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


}

enum BridgeError: LocalizedError {
    case unsupported, malformedStore, missingSaver, concurrentChange, wrongSession
    var errorDescription: String? {
        switch self {
        case .unsupported: return "Required private wallpaper symbols are unavailable on this macOS"
        case .malformedStore: return "Wallpaper settings cannot be read safely"
        case .missingSaver: return "The Cybercenter saver bundle is not installed for this account"
        case .concurrentChange: return "Wallpaper changed during update; no concurrent changes were overwritten"
        case .wrongSession: return "The current account is not the confirmed locked console session"
        }
    }
}
