import AppKit
import Foundation

let args = CommandLine.arguments
let application = NSApplication.shared
application.setActivationPolicy(.prohibited)
enum Runtime { @MainActor static var bridge: LockScreenBridge? }

if args.contains("--test-agents") { AgentTelemetry.test(); exit(0) }
if args.contains("--test-session") {
    let uidKey = kCGSessionUserIDKey as String
    let consoleKey = kCGSessionOnConsoleKey as String
    let doneKey = kCGSessionLoginDoneKey as String
    let active: [String: Any] = [uidKey: 501, consoleKey: true, doneKey: true]
    precondition(LockScreenBridge.sessionState(active, uid: 501)?.locked == false)
    var locked = active
    locked["CGSSessionScreenIsLocked"] = true
    precondition(LockScreenBridge.sessionState(locked, uid: 501)?.locked == true)
    var background = active
    background[consoleKey] = false
    precondition(LockScreenBridge.sessionState(background, uid: 501)?.locked == nil)
    precondition(LockScreenBridge.sessionState(active, uid: 502) == nil)
    precondition(LockScreenBridge.sessionState(nil, uid: 501) == nil)
    print("PASS foreground unlock, confirmed lock, unknown background and foreign/missing session")
    exit(0)
}
if args.contains("--collect-agents") {
    do { try AgentTelemetry.publish(); print("Published allowlisted local agent aggregates"); exit(0) }
    catch { fputs("\(error.localizedDescription)\n", stderr); exit(1) }
}

if args.contains("--probe") {
    let supported = LockScreenBridge.probe()
    print("Private wallpaper runtime:", supported ? "available" : "unavailable")
    if let state = LockScreenBridge.session() {
        print("Own session on console:", state.onConsole, "locked:", state.locked.map(String.init) ?? "unknown")
    } else { print("Own session state: unknown") }
    exit(supported ? 0 : 1)
}

if args.contains("--test-routes") {
    let routes = LockScreenRoutes(home: URL(fileURLWithPath: "/Users/example"))
    let desktop: [String: Any] = ["Content": ["Choices": [["Provider": "default"]]]]
    let root: [String: Any] = ["AllSpacesAndDisplays": ["Type": "linked", "Linked": desktop], "SystemDefault": ["Desktop": desktop, "Idle": desktop, "Type": "individual"]]
    func encode(_ value: [String: Any]) throws -> Data { try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0) }
    do {
        let original = try encode(root)
        let (promoted, saved) = try routes.planPromotion(original)
        let restored = try routes.planRestore(promoted, saved: saved)
        let restoredRoot = try PropertyListSerialization.propertyList(from: restored, options: [], format: nil) as! [String: Any]
        let all = restoredRoot["AllSpacesAndDisplays"] as! [String: Any]
        precondition(NSDictionary(dictionary: all["Desktop"] as! [String: Any]).isEqual(to: desktop))
        var changedRoot = try PropertyListSerialization.propertyList(from: promoted, options: [], format: nil) as! [String: Any]
        changedRoot["AllSpacesAndDisplays"] = ["Desktop": desktop, "Type": "individual"]
        let current = try encode(changedRoot)
        let safe = try routes.planRestore(current, saved: saved)
        let safeRoot = try PropertyListSerialization.propertyList(from: safe, options: [], format: nil) as! [String: Any]
        precondition(NSDictionary(dictionary: safeRoot["AllSpacesAndDisplays"] as! [String: Any]).isEqual(to: changedRoot["AllSpacesAndDisplays"] as! [String: Any]))
        // An explicit Idle change during the lock must survive restoration.
        var idleChanged = try PropertyListSerialization.propertyList(from: promoted, options: [], format: nil) as! [String: Any]
        var scoped = idleChanged["SystemDefault"] as! [String: Any]
        let newIdle: [String: Any] = ["Content": ["Choices": [["Provider": "user-selected-new-idle"]]]]
        scoped["Idle"] = newIdle
        idleChanged["SystemDefault"] = scoped
        let idleRestored = try routes.planRestore(encode(idleChanged), saved: saved)
        let idleRoot = try PropertyListSerialization.propertyList(from: idleRestored, options: [], format: nil) as! [String: Any]
        let idleScope = idleRoot["SystemDefault"] as! [String: Any]
        precondition(NSDictionary(dictionary: idleScope["Idle"] as! [String: Any]).isEqual(to: newIdle))
        print("PASS native lock-route promotion, desktop restoration and concurrent user choice preservation; no system settings changed")
        exit(0)
    } catch { fputs("\(error)\n", stderr); exit(1) }
}

Task { @MainActor in
    let bridge = LockScreenBridge()
    Runtime.bridge = bridge
    do {
        if args.contains("--restore") {
            try await LockScreenRoutes().restoreOwnedDesktop()
            print("Restored only Desktop descriptors still owned by Cybercenter")
            exit(0)
        }
        if args.contains("--test-agent-refresh") {
            try await LockScreenRoutes().testAgentRefresh()
            print("PASS own WallpaperAgent stop/restart; no wallpaper descriptors changed")
            exit(0)
        }

        if args.contains("--prewarm") || args.contains("--prewarm-check") {
            try await bridge.prewarm()
            print("Native wallpaper surface acquired; no lock or settings mutation requested")
            if args.contains("--prewarm-check") { try await Task.sleep(nanoseconds: 5_000_000_000) }
            exit(0)
        }
        if args.contains("--watch") {
            try await bridge.startWatching()
        } else {
            print("Usage: CybercenterLockScreenBridge --probe | --prewarm | --test-routes | --watch")
            exit(2)
        }
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
application.run()
