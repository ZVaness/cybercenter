import Foundation
import Darwin

/// Local aggregate metrics only. Never reads command arguments, chat titles,
/// prompts, message history, credentials or agent output.
enum AgentTelemetry {
    struct Sample {
        let pid: Int
        let parent: Int
        let cpu: Double
        let rssKiB: Double
        let executable: String
    }

    static func parse(_ output: String) -> [Sample] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(maxSplits: 4, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 5, let pid = Int(parts[0]), let parent = Int(parts[1]),
                  let cpu = Double(parts[2]), let rss = Double(parts[3]), cpu.isFinite, rss.isFinite else { return nil }
            return Sample(pid: pid, parent: parent, cpu: max(0, cpu), rssKiB: max(0, rss), executable: String(parts[4]))
        }
    }

    private static func run(_ executable: String, _ arguments: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = arguments
        p.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C", "HOME": NSHomeDirectory()]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0, data.count <= 4 * 1024 * 1024 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func descendants(_ roots: Set<Int>, samples: [Sample]) -> Set<Int> {
        var result = roots
        while true {
            let next = Set(samples.filter { result.contains($0.parent) }.map(\.pid))
            let previous = result.count
            result.formUnion(next)
            if result.count == previous { return result }
        }
    }

    static func groups(samples: [Sample], gatewayPID: Int?, processesAvailable: Bool, servicesAvailable: Bool) -> [[String: Any]] {
        let cli = descendants(Set(samples.filter { URL(fileURLWithPath: $0.executable).lastPathComponent == "codex" }.map(\.pid)), samples: samples)
        let app = Set(samples.filter { $0.executable.hasPrefix("/Applications/ChatGPT.app/") && !cli.contains($0.pid) }.map(\.pid))
        let gateway = descendants(Set(gatewayPID.map { [$0] } ?? []), samples: samples).subtracting(cli)
        let ollama = descendants(Set(samples.filter { $0.executable.lowercased().contains("/ollama") }.map(\.pid)), samples: samples)
        return [("Codex app", app, processesAvailable), ("Codex CLI", cli, processesAvailable), ("Octa gateway", gateway, processesAvailable && servicesAvailable), ("Ollama", ollama, processesAvailable)].map { name, pids, available in
            let rows = samples.filter { pids.contains($0.pid) }
            return ["name": name, "processes": rows.count, "available": available,
                    "cpu": available ? rows.reduce(0) { $0 + $1.cpu } as Any : NSNull(),
                    "memory_mib": available ? rows.reduce(0) { $0 + $1.rssKiB } / 1024 as Any : NSNull()]
        }
    }

    private static func recentChats(home: URL) -> Int? {
        let db = home.appendingPathComponent(".codex/state_5.sqlite")
        guard FileManager.default.fileExists(atPath: db.path),
              let output = run("/usr/bin/sqlite3", ["-readonly", "-cmd", ".timeout 100", db.path,
                "SELECT count(*) FROM threads WHERE archived=0 AND updated_at >= strftime('%s','now')-900;"]) else { return nil }
        return Int(output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func publish() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let output = run("/bin/ps", ["-U", String(getuid()), "-o", "pid=,ppid=,pcpu=,rss=,comm="])
        let services = run("/bin/launchctl", ["list"])
        let gatewayLine = services?.split(separator: "\n").first { $0.split(whereSeparator: \.isWhitespace).last == "ai.octa.gateway" }
        let gatewayPID = gatewayLine.flatMap { Int($0.split(whereSeparator: \.isWhitespace).first ?? "") }
        var snapshot: [String: Any] = ["generated_at": Int(Date().timeIntervalSince1970),
            "agents": groups(samples: parse(output ?? ""), gatewayPID: gatewayPID, processesAvailable: output != nil, servicesAvailable: services != nil)]
        snapshot["codex_recent_15m"] = recentChats(home: home).map { $0 as Any } ?? NSNull()
        let data = try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys])
        let relative = "Library/Application Support/CybercenterSaver/agents.json"
        let normal = home.appendingPathComponent(relative)
        try write(data, to: normal)
    }

    private static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func test() {
        let samples = parse("10 1 3.0 1024 /Applications/ChatGPT.app/Contents/MacOS/ChatGPT\n20 10 5.0 2048 /Applications/ChatGPT.app/Contents/Resources/codex\n21 20 7.0 1024 /usr/bin/python3\n30 1 2.0 1024 /usr/bin/python3\nmalformed")
        let rows = groups(samples: samples, gatewayPID: 30, processesAvailable: true, servicesAvailable: true)
        precondition(rows[0]["processes"] as? Int == 1)
        precondition(rows[1]["processes"] as? Int == 2)
        precondition(rows[1]["cpu"] as? Double == 12)
        precondition(rows[2]["processes"] as? Int == 1)
        let unavailable = groups(samples: [], gatewayPID: nil, processesAvailable: false, servicesAvailable: false)
        precondition(unavailable.allSatisfy { $0["available"] as? Bool == false })
        print("PASS agent process grouping, descendant accounting, malformed rows and unavailable-source handling")
    }
}
