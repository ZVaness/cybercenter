import Foundation
import AppKit
import Darwin

/// Arm Desktop before locking: loginwindow selects its provider at the shield
/// edge. Preserve an exact journal for explicit removal, not per-lock churn.
final class LockScreenRoutes {
    let store: URL
    let journal: URL
    let saver: URL
    var hasJournal: Bool { FileManager.default.fileExists(atPath: journal.path) }

    func isPromoted() throws -> Bool {
        var found = false
        var allOwned = true
        _ = map(try dictionary(Data(contentsOf: store))) { _, node in
            found = true
            allOwned = allOwned && owns(node["Desktop"])
            return node
        }
        return found && allOwned
    }

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        store = home.appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store/Index.plist")
        journal = home.appendingPathComponent("Library/Application Support/CybercenterSaver/lockscreen-descriptors.plist")
        saver = home.appendingPathComponent("Library/Screen Savers/Cybercenter.saver")
    }
    func validateSaver() throws {
        guard FileManager.default.fileExists(atPath: saver.appendingPathComponent("Contents/MacOS/Cybercenter").path) else { throw BridgeError.missingSaver }
    }
    private func dictionary(_ data: Data) throws -> [String: Any] {
        guard let root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { throw BridgeError.malformedStore }
        return root
    }
    private func data(_ root: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }
    private func mode() throws -> [String: Any] {
        // A canonical file URL without a trailing slash is required by the host.
        let url = URL(fileURLWithPath: saver.path, isDirectory: false).absoluteString
        let configuration = try data(["module": ["relative": url]])
        return ["Content": ["Choices": [["Provider": "com.apple.wallpaper.choice.screen-saver", "Files": [], "Configuration": configuration]], "Shuffle": "$null", "EncodedOptionValues": "$null"], "LastSet": Date(), "LastUse": Date()]
    }
    private func owns(_ value: Any?) -> Bool {
        guard let mode = value as? [String: Any], let content = mode["Content"] as? [String: Any],
              let choices = content["Choices"] as? [[String: Any]], let first = choices.first,
              first["Provider"] as? String == "com.apple.wallpaper.choice.screen-saver",
              let raw = first["Configuration"] as? Data, let cfg = try? dictionary(raw),
              let module = cfg["module"] as? [String: Any], let relative = module["relative"] as? String,
              let url = URL(string: relative) else { return false }
        return url.path == saver.path
    }
    // Relevant containers can be nested under display/Space dictionaries.
    private func map(_ input: [String: Any], path: String = "", edit: (String, [String: Any]) throws -> [String: Any]) rethrows -> [String: Any] {
        var result = input
        if input["Desktop"] != nil || input["Linked"] != nil || input["Idle"] != nil {
            return try edit(path, input)
        }
        for (key, value) in input {
            if let child = value as? [String: Any] {
                result[key] = try map(child, path: path + "/" + key, edit: edit)
            }
        }
        return result
    }

    func planPromotion(_ original: Data) throws -> (Data, Data) {
        let root = try dictionary(original)
        let selected = try mode()
        var saved: [String: Any] = [:]
        let updated = map(root) { path, node in
            var next = node
            var backup: [String: Any] = [:]
            for key in ["Linked", "Desktop", "Type"] { if let value = node[key] { backup[key] = value } }
            saved[path] = backup
            next.removeValue(forKey: "Linked")
            next["Desktop"] = selected
            next["Type"] = "individual"
            return next
        }
        return (try data(updated), try data(saved))
    }

    func planRestore(_ original: Data, saved: Data) throws -> Data {
        let backup = try dictionary(saved)
        let updated = map(try dictionary(original)) { path, node in
            guard owns(node["Desktop"]), let previous = backup[path] as? [String: Any] else { return node }
            var next = node
            // Never remove a newly selected Desktop or overwrite changed Idle choices.
            next.removeValue(forKey: "Desktop")
            next.removeValue(forKey: "Linked")
            if let desktop = previous["Desktop"] { next["Desktop"] = desktop }
            if let linked = previous["Linked"] { next["Desktop"] = linked }
            next["Type"] = "individual"
            return next
        }
        return try data(updated)
    }

    @MainActor
    func armDesktop() async throws {
        guard LockScreenBridge.session() != nil else { throw BridgeError.wrongSession }
        if hasJournal {
            guard try isPromoted() else { throw BridgeError.concurrentChange }
            return
        }
        try validateSaver()
        try await withStoppedAgent {
            guard LockScreenBridge.session() != nil else { throw BridgeError.wrongSession }
            let original = try Data(contentsOf: store)
            let (updated, saved) = try planPromotion(original)
            try FileManager.default.createDirectory(at: journal.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try saved.write(to: journal, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: journal.path)
            guard try Data(contentsOf: store) == original else {
                try FileManager.default.removeItem(at: journal)
                throw BridgeError.concurrentChange
            }
            try updated.write(to: store, options: .atomic)
        }
        guard try isPromoted() else { throw BridgeError.concurrentChange }
    }

    @MainActor
    func restoreOwnedDesktop() async throws {
        guard hasJournal else { return }
        try await withStoppedAgent {
            let original = try Data(contentsOf: store)
            let saved = try Data(contentsOf: journal)
            let restored = try planRestore(original, saved: saved)
            guard try Data(contentsOf: store) == original else { throw BridgeError.concurrentChange }
            try restored.write(to: store, options: .atomic)
            try FileManager.default.removeItem(at: journal)
        }
    }

    @MainActor
    private func withStoppedAgent(_ update: () throws -> Void) async throws {
        // NSRunningApplication is scoped to this graphical login session.
        // No process belonging to another login is selected or terminated.
        let old = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.wallpaper.agent")
        guard !old.isEmpty else { throw BridgeError.agentUnavailable }
        for app in old { app.terminate() }
        let deadline = Date().addingTimeInterval(2)
        while old.contains(where: { !$0.isTerminated }) && Date() < deadline {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        guard old.allSatisfy({ $0.isTerminated }) else { throw BridgeError.agentUnavailable }
        do {
            try update()
        } catch {
            try? await restartAgent(excluding: Set(old.map(\.processIdentifier)))
            throw error
        }
        try await restartAgent(excluding: Set(old.map(\.processIdentifier)))
    }

    @MainActor
    func testAgentRefresh() async throws { try await withStoppedAgent {} }

    @MainActor
    private func restartAgent(excluding old: Set<pid_t>) async throws {
        // launchd owns this process; Launch Services refuses direct launches
        // on modern macOS. Wait for the scoped service's automatic restart.
        // A generation can respawn before the store transaction completes.
        // Do not accept it as fresh: it already cached the previous Desktop.
        // Terminate that scoped generation without an exit flush, which
        // would overwrite the just-committed, journaled descriptors.
        let raced = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.wallpaper.agent")
            .filter { !old.contains($0.processIdentifier) && !$0.isTerminated }
        for app in raced { app.forceTerminate() }
        let excluded = old.union(raced.map(\.processIdentifier))
        let deadline = Date().addingTimeInterval(10)
        repeat {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.wallpaper.agent")
            if apps.contains(where: { !excluded.contains($0.processIdentifier) && !$0.isTerminated }) { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        } while Date() < deadline
        throw BridgeError.agentUnavailable
    }

}
