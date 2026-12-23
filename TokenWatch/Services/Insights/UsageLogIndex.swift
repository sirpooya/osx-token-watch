//
//  UsageLogIndex.swift
//  TokenWatch
//

import Foundation

/// Every session file on this Mac, read once and then only where it grew.
nonisolated struct UsageLogIndex {
    /// Raise it when a file has to be read again from the start
    private static let version = 2
    /// Claude Code deletes a session file after 30 days. What was read from it stays this long.
    private static let retention: TimeInterval = 90 * 86_400
    private static let claudeRetention: TimeInterval = 30 * 86_400

    private struct Saved: Codable {
        var version: Int
        var files: [UsageLogFile]
        /// Not in an index from before these were kept
        var lastRead: Date?
        var claudeSince: Date?
    }

    var files: [UsageLogFile] = []
    private var lastRead: Date?
    /// No Claude session written to after this was deleted unread
    private var claudeSince: Date?
    /// Codex keeps its titles in one list, not in the session files
    var codexTitles: [String: String] = [:]

    // MARK: - Saving

    static func load(from url: URL) -> UsageLogIndex {
        guard let data = try? Data(contentsOf: url),
              var saved = try? PropertyListDecoder().decode(Saved.self, from: data) else { return UsageLogIndex() }
        if saved.version != version {
            // Good enough to show until the logs are read again, and all there is of a file that is gone
            for file in saved.files.indices { saved.files[file].offset = 0 }
        }
        return UsageLogIndex(files: saved.files, lastRead: saved.lastRead, claudeSince: saved.claudeSince)
    }

    func save(to url: URL) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(Saved(version: Self.version, files: files, lastRead: lastRead, claudeSince: claudeSince)).write(to: url, options: .atomic)
    }

    init() {}

    private init(files: [UsageLogFile], lastRead: Date?, claudeSince: Date?) {
        self.files = files
        self.lastRead = lastRead
        self.claudeSince = claudeSince
    }

    // MARK: - Reading

    /// From when on every Claude session is in here: 30 days before the first reading, as long as no
    /// 30 days went by without one
    func claudeIsCompleteSince(now: Date = Date()) -> Date {
        let oldest = now.addingTimeInterval(-Self.retention)
        return max(claudeSince ?? now.addingTimeInterval(-Self.claudeRetention), oldest)
    }

    private mutating func noteReading(now: Date) {
        let kept = now.addingTimeInterval(-Self.claudeRetention)
        if claudeSince == nil || (lastRead ?? .distantPast) < kept { claudeSince = kept }
        lastRead = now
    }

    private struct Found {
        var path: String
        var provider: ProviderType
        var size: UInt64
        var modified: Double
        var created: Double
    }

    private static func sessionFiles(home: URL) -> [Found] {
        let folders: [(String, ProviderType)] = [
            (".claude/projects", .claude), (".codex/sessions", .codex), (".codex/archived_sessions", .codex)
        ]
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .creationDateKey]
        return folders.flatMap { folder, provider -> [Found] in
            let walker = FileManager.default.enumerator(at: home.appendingPathComponent(folder), includingPropertiesForKeys: Array(keys))
            return (walker?.compactMap { $0 as? URL } ?? []).compactMap { url in
                guard url.pathExtension == "jsonl" || url.path.hasSuffix(".jsonl.zst"), let values = try? url.resourceValues(forKeys: keys) else { return nil }
                return Found(path: url.path, provider: provider, size: UInt64(values.fileSize ?? 0),
                             modified: values.contentModificationDate?.timeIntervalSince1970 ?? 0,
                             created: values.creationDate?.timeIntervalSince1970 ?? 0)
            }
        }
    }

    /// They are not saved with the rest, so a loaded index needs them read again
    mutating func readTitles(home: URL) {
        codexTitles = Self.readCodexTitles(home: home)
    }

    /// Reads whatever is new. `progress` gets 0 to 1 by bytes, from any thread. Returns whether
    /// anything changed. With `recent` it leaves the files alone that were last written before that.
    mutating func update(
        home: URL, recent: Date = .distantPast, now: Date = Date(), progress: @escaping @Sendable (Double) -> Void
    ) -> Bool {
        let found = Self.sessionFiles(home: home)
        readTitles(home: home)
        let known = Dictionary(files.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })

        var results: [UsageLogFile] = []
        var pending: [UsageLogFile] = []
        var sizes: [UInt64] = []
        var isAgentNew = false
        for item in found {
            var file = known[item.path] ?? UsageLogFile(path: item.path, provider: item.provider)
            let agent = file.agent ?? Self.agent(of: item)
            if known[item.path] != nil, file.agent == nil { isAgentNew = true }
            file.agent = agent
            if file.modified == item.modified, file.offset > 0 {
                results.append(file)
                continue
            }
            if item.modified < recent.timeIntervalSince1970 {
                if known[item.path] != nil { results.append(file) }
                continue
            }
            // Shorter than what was read: rewritten, so start over
            if file.offset == 0 || item.size < file.offset || file.isCompressed {
                file = UsageLogFile(path: item.path, provider: item.provider)
                file.agent = agent
            }
            file.modified = item.modified
            file.created = item.created
            pending.append(file)
            sizes.append(item.size - file.offset)
        }

        let oldest = now.timeIntervalSince1970 - Self.retention
        let paths = Set(found.map(\.path))
        let gone = files.filter { !paths.contains($0.path) }
        // Codex archives and compresses its files. That one is read under its new path.
        let moved = Set(found.filter { $0.provider == .codex }.map { UsageLogFile(path: $0.path, provider: $0.provider).name })
        let kept = gone.filter { $0.modified > oldest && !($0.provider == .codex && moved.contains($0.name)) }
        // An index from before the date was kept is saved once more for it
        let isUndated = claudeSince == nil
        noteReading(now: now)
        guard !pending.isEmpty || kept.count != gone.count else {
            if isAgentNew { files = results + kept }
            return isAgentNew || isUndated && !files.isEmpty
        }

        // Biggest first, so one long file is not left running alone at the end
        let order = pending.indices.sorted { sizes[$0] > sizes[$1] }
        let total = max(1, Double(sizes.reduce(0, +)))
        let lock = NSLock()
        var next = 0
        var done = 0.0
        var read: [UsageLogFile] = []
        // Half the cores: this runs while the user works
        DispatchQueue.concurrentPerform(iterations: max(2, ProcessInfo.processInfo.activeProcessorCount / 2)) { _ in
            while true {
                lock.lock()
                let position = next
                next += 1
                lock.unlock()
                guard position < order.count else { return }
                var reader = UsageLogReader(continuing: pending[order[position]])
                let isRead = reader.readToEnd()
                lock.lock()
                if isRead { read.append(reader.file) }
                done += Double(sizes[order[position]])
                let fraction = done / total
                lock.unlock()
                progress(fraction)
            }
        }
        files = results + read + kept
        return true
    }

    /// Claude Code writes a small file next to the one of each subagent
    private static func agent(of file: Found) -> String {
        guard file.provider == .claude, file.path.contains("/subagents/"),
              let data = FileManager.default.contents(atPath: String(file.path.dropLast(6)) + ".meta.json"),
              let entry = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return "" }
        return entry["agentType"] as? String ?? ""
    }

    private static func readCodexTitles(home: URL) -> [String: String] {
        guard let text = try? String(contentsOf: home.appendingPathComponent(".codex/session_index.jsonl"), encoding: .utf8) else { return [:] }
        var titles: [String: String] = [:]
        for line in text.split(separator: "\n") {
            guard let entry = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
                  let id = entry["id"] as? String, let name = entry["thread_name"] as? String else { continue }
            titles[id] = name
        }
        return titles
    }
}
