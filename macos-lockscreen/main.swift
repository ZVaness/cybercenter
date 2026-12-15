import AppKit
import Foundation

let args = CommandLine.arguments
let application = NSApplication.shared
application.setActivationPolicy(.prohibited)
enum Runtime { @MainActor static var bridge: LockScreenBridge? }

if args.contains("--probe") {
    let supported = LockScreenBridge.probe()
    print("Private wallpaper runtime:", supported ? "available" : "unavailable")
    if let state = LockScreenBridge.session() {
        print("Own session on console:", state.onConsole, "locked:", state.locked)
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
        print("PASS native lock-route promotion, desktop restoration and concurrent user choice preservation; no system settings changed")
        exit(0)
    } catch { fputs("\(error)\n", stderr); exit(1) }
}

Task { @MainActor in
    let bridge = LockScreenBridge()
    Runtime.bridge = bridge
    do {
        if args.contains("--prewarm") {
            try await bridge.prewarm()
            print("Native wallpaper surface acquired; no lock or settings mutation requested")
            exit(0)
        }
        print("Usage: CybercenterLockScreenBridge --probe | --prewarm | --test-routes")
        print("This prototype does not activate or change the lock screen.")
        exit(2)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
application.run()
