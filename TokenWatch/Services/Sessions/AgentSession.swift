//
//  AgentSession.swift
//  TokenWatch
//

import Foundation

/// A Claude Code or Codex session that is open on this Mac right now
nonisolated struct AgentSession: Identifiable, Equatable, Sendable {
    enum State: Int, Sendable {
        /// It asked something, or needs a permission
        case waiting
        case working
        case idle
    }

    let id: String
    let provider: ProviderType
    /// The session's own name, or its project when it has none
    let title: String
    let folder: String
    /// Where it was started, by the tool's own word ("claude-vscode", "codex_vscode", "cli")
    let origin: String
    let state: State
    /// When it got into that state
    let since: Date
    /// 0 when it is not known which program runs it
    let pid: Int32

    var project: String { (folder as NSString).lastPathComponent }
    var isInEditor: Bool { origin.contains("vscode") }

    /// What needs the user first, then what works, then the ones that finished last
    static func inOrder(_ sessions: [AgentSession]) -> [AgentSession] {
        sessions.sorted {
            if $0.state != $1.state { return $0.state.rawValue < $1.state.rawValue }
            return $0.since == $1.since ? $0.id < $1.id : $0.since > $1.since
        }
    }
}

// MARK: - Claude Code

/// Claude Code keeps one small file per open session, with its state
nonisolated enum ClaudeSessionFiles {
    static func read(home: URL, startOf: (Int32) -> Date? = { ProcessLookup.info($0)?.started }) -> [AgentSession] {
        let folder = home.appendingPathComponent(".claude/sessions")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let data = try? Data(contentsOf: file), let session = parse(data) else { return nil }
            // The file of a session that crashed stays behind, and its number can belong to another program by now
            guard let started = startOf(session.pid), started <= session.opened.addingTimeInterval(60) else { return nil }
            return session.session
        }
    }

    static func parse(_ data: Data) -> (pid: Int32, opened: Date, session: AgentSession)? {
        struct File: Decodable {
            let pid: Int32
            let sessionId: String
            let cwd: String
            let startedAt: Double
            let entrypoint: String?
            let name: String?
            let status: String?
            let statusUpdatedAt: Double?
        }
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        let state: AgentSession.State
        switch file.status {
        case "busy": state = .working
        case "waiting": state = .waiting
        default: state = .idle
        }
        let opened = Date(timeIntervalSince1970: file.startedAt / 1000)
        let name = file.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (file.pid, opened, AgentSession(
            id: file.sessionId,
            provider: .claude,
            title: name.isEmpty ? (file.cwd as NSString).lastPathComponent : name,
            folder: file.cwd,
            origin: file.entrypoint ?? "cli",
            state: state,
            since: file.statusUpdatedAt.map { Date(timeIntervalSince1970: $0 / 1000) } ?? opened,
            pid: file.pid
        ))
    }
}

// MARK: - Codex

/// Codex keeps no list of open sessions, so its log files stand in for one: a session whose log was
/// written to in the last hour counts as open while Codex is running.
nonisolated struct CodexSessionFiles {
    /// The first line of a log never changes, and it can be long
    private var heads: [String: Head?] = [:]

    struct Head: Equatable {
        let id: String
        let folder: String
        let origin: String
    }

    private static let openFor: TimeInterval = 3600
    /// A log that says "started" but was not written to for this long was left behind
    private static let workingFor: TimeInterval = 600

    mutating func read(home: URL, now: Date = Date(), processes: [(pid: Int32, folder: String)]) -> [AgentSession] {
        guard !processes.isEmpty else { return [] }
        let names = Self.names(home: home)
        var sessions: [AgentSession] = []
        for (file, changed) in recentLogs(home: home, now: now) {
            let head: Head?
            if let known = heads[file.path] { head = known } else {
                head = Self.head(of: file)
                heads[file.path] = .some(head)
            }
            guard let head else { continue }
            let turn = Self.lastTurn(in: Self.tail(of: file))
            // Nothing about a turn near the end means a long answer is being written
            let isWorking = (turn?.isRunning ?? true) && now.timeIntervalSince(changed) < Self.workingFor
            sessions.append(AgentSession(
                id: head.id,
                provider: .codex,
                title: names[head.id] ?? (head.folder as NSString).lastPathComponent,
                folder: head.folder,
                origin: head.origin,
                state: isWorking ? .working : .idle,
                since: turn?.time ?? changed,
                pid: processes.first { $0.folder == head.folder }?.pid ?? 0
            ))
        }
        return sessions
    }

    /// Folders are named after the day a session began, and one can go on for days
    private func recentLogs(home: URL, now: Date) -> [(URL, Date)] {
        let calendar = Calendar(identifier: .gregorian)
        return (0..<7).flatMap { back -> [(URL, Date)] in
            guard let day = calendar.date(byAdding: .day, value: -back, to: now) else { return [] }
            let part = calendar.dateComponents([.year, .month, .day], from: day)
            let path = String(format: ".codex/sessions/%04d/%02d/%02d", part.year ?? 0, part.month ?? 0, part.day ?? 0)
            let files = (try? FileManager.default.contentsOfDirectory(at: home.appendingPathComponent(path),
                                                                      includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            return files.compactMap { file in
                guard file.pathExtension == "jsonl",
                      let changed = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      now.timeIntervalSince(changed) < Self.openFor else { return nil }
                return (file, changed)
            }
        }
    }

    /// nil for a subagent, which belongs to the session that started it
    static func head(of file: URL) -> Head? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        var line = Data()
        while line.count < 4_000_000, let part = try? handle.read(upToCount: 65_536), !part.isEmpty {
            if let end = part.firstIndex(of: 10) {
                line.append(part[..<end])
                break
            }
            line.append(part)
        }
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let payload = object["payload"] as? [String: Any],
              let id = payload["id"] as? String, let folder = payload["cwd"] as? String,
              !(payload["source"] is [String: Any]) else { return nil }
        return Head(id: id, folder: folder, origin: payload["originator"] as? String ?? "cli")
    }

    static func tail(of file: URL) -> Data {
        guard let handle = try? FileHandle(forReadingFrom: file), let end = try? handle.seekToEnd() else { return Data() }
        defer { try? handle.close() }
        try? handle.seek(toOffset: end > 262_144 ? end - 262_144 : 0)
        return (try? handle.readToEnd()) ?? Data()
    }

    /// Whether the last turn in a piece of a log is still running
    static func lastTurn(in tail: Data) -> (isRunning: Bool, time: Date?)? {
        let marks = [Data(#""task_started""#.utf8), Data(#""task_complete""#.utf8), Data(#""turn_aborted""#.utf8)]
        for line in tail.split(separator: 10).reversed() where marks.contains(where: { line.range(of: $0) != nil }) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  object["type"] as? String == "event_msg",
                  let kind = (object["payload"] as? [String: Any])?["type"] as? String,
                  ["task_started", "task_complete", "turn_aborted"].contains(kind) else { continue }
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions.insert(.withFractionalSeconds)
            return (kind == "task_started", (object["timestamp"] as? String).flatMap(formatter.date))
        }
        return nil
    }

    /// The names Codex gives its sessions. The last line about one counts.
    private static func names(home: URL) -> [String: String] {
        struct Line: Decodable {
            let id: String
            let thread_name: String?
        }
        guard let data = try? Data(contentsOf: home.appendingPathComponent(".codex/session_index.jsonl")) else { return [:] }
        return data.split(separator: 10).reduce(into: [:]) { names, line in
            if let line = try? JSONDecoder().decode(Line.self, from: Data(line)), let name = line.thread_name, !name.isEmpty {
                names[line.id] = name
            }
        }
    }
}
