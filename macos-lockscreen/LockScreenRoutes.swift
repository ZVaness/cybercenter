import Foundation

/// Only Desktop descriptors are temporarily promoted, after a confirmed lock.
/// On unlock, restore only descriptors still owned by this module.
final class LockScreenRoutes {
    let store: URL
    let journal: URL
    let saver: URL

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

}
