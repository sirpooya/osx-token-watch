//
//  UsageLogFile.swift
//  TokenWatch
//
//  What Insights keeps of one Claude Code or Codex session file. Only counts, times and names: no
//  prompts, replies or file contents.
//

import Foundation

/// One model reply and the tokens it used. The four token kinds stay apart, they are priced
/// differently.
nonisolated struct UsageCall {
    /// Same for every copy of the reply: Claude Code writes one line per content block, and a
    /// resumed or forked session starts with a copy of the old one
    var id: UInt64
    var time: Double
    var branch: Int32
    var model: Int32
    var input: Int32
    var output: Int32
    var cacheRead: Int32
    var cacheWrite5m: Int32
    var cacheWrite1h: Int32
    var isFast: Bool

    /// All the model was sent for it
    var prompt: Int { Int(input) + Int(cacheRead) + Int(cacheWrite5m) + Int(cacheWrite1h) }
}

nonisolated struct UsageToolEvent {
    enum Kind: UInt8 {
        case read, skill, agent, mcp, command, toolSearch, compact
        /// Any other tool, by name
        case tool
        /// A file that was changed. `part` is 1 when it was written as a whole.
        case edit
        /// A program the shell ran
        case shell
        /// The shell did more than look around, which is how an edit gets checked
        case check
        case commit
    }

    var id: UInt64
    var time: Double
    var kind: Kind
    /// File path, skill, agent, command, program or tool
    var name: Int32
    /// Which part of the file was read, so two different parts are not a repeat
    var part: UInt64
    /// What the read returned: a fingerprint, to tell a repeat from a file that changed, and its
    /// size, about. 0 until the result is seen.
    var content: UInt64 = 0
    var tokens: Int32 = 0
}

nonisolated struct UsageLogFile {
    var path: String
    var provider: ProviderType
    /// How far the file has been read. The next scan starts here, except in a compressed file, which
    /// never grows.
    var offset: UInt64 = 0
    var modified: Double = 0
    var created: Double = 0
    /// The session this file belongs to. A subagent's file carries its parent's.
    var session = ""
    var isSubagent = false
    /// The subagent's type. Empty when it has none, nil when it was not looked up yet.
    var agent: String?
    /// The folder the session was opened in
    var folder = ""
    var title = ""
    /// The user named the session, so a generated title no longer replaces it
    var hasOwnTitle = false
    /// Start of the first prompt, for a session that never got a title
    var firstPrompt = ""
    /// Codex: this file has per-reply records, so its running totals are ignored
    var hasReplyRecords = false
    var codexModel = ""
    var codexBranch = ""
    var strings: [String] = []
    var calls: [UsageCall] = []
    var tools: [UsageToolEvent] = []
    var turns: [UsageTurn] = []

    init(path: String, provider: ProviderType) {
        self.path = path
        self.provider = provider
    }

    var isCompressed: Bool { path.hasSuffix(".zst") }

    /// The same for a file and its compressed copy, wherever Codex moved it
    var name: String {
        let name = (path as NSString).lastPathComponent
        return isCompressed ? String(name.dropLast(4)) : name
    }
}

// MARK: - Saving

/// The three arrays are saved as raw bytes: there are hundreds of thousands of rows, and encoding each
/// one took longer than reading the logs again.
nonisolated extension UsageLogFile: Codable {
    private enum Key: String, CodingKey {
        case path, provider, offset, modified, created, session, isSubagent, folder, title, hasOwnTitle, firstPrompt
        case hasReplyRecords, codexModel, codexBranch, strings, calls, tools, turns, agent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        path = try c.decode(String.self, forKey: .path)
        provider = try c.decode(ProviderType.self, forKey: .provider)
        offset = try c.decode(UInt64.self, forKey: .offset)
        modified = try c.decode(Double.self, forKey: .modified)
        created = try c.decode(Double.self, forKey: .created)
        session = try c.decode(String.self, forKey: .session)
        isSubagent = try c.decode(Bool.self, forKey: .isSubagent)
        folder = try c.decode(String.self, forKey: .folder)
        title = try c.decode(String.self, forKey: .title)
        hasOwnTitle = try c.decode(Bool.self, forKey: .hasOwnTitle)
        firstPrompt = try c.decode(String.self, forKey: .firstPrompt)
        hasReplyRecords = try c.decode(Bool.self, forKey: .hasReplyRecords)
        codexModel = try c.decode(String.self, forKey: .codexModel)
        codexBranch = try c.decode(String.self, forKey: .codexBranch)
        strings = try c.decode([String].self, forKey: .strings)
        calls = try Self.rows(c.decode(Data.self, forKey: .calls))
        tools = try Self.rows(c.decode(Data.self, forKey: .tools))
        agent = try c.decodeIfPresent(String.self, forKey: .agent)
        turns = try c.decodeIfPresent(Data.self, forKey: .turns).map(Self.rows) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(path, forKey: .path)
        try c.encode(provider, forKey: .provider)
        try c.encode(offset, forKey: .offset)
        try c.encode(modified, forKey: .modified)
        try c.encode(created, forKey: .created)
        try c.encode(session, forKey: .session)
        try c.encode(isSubagent, forKey: .isSubagent)
        try c.encode(folder, forKey: .folder)
        try c.encode(title, forKey: .title)
        try c.encode(hasOwnTitle, forKey: .hasOwnTitle)
        try c.encode(firstPrompt, forKey: .firstPrompt)
        try c.encode(hasReplyRecords, forKey: .hasReplyRecords)
        try c.encode(codexModel, forKey: .codexModel)
        try c.encode(codexBranch, forKey: .codexBranch)
        try c.encodeIfPresent(agent, forKey: .agent)
        try c.encode(strings, forKey: .strings)
        try c.encode(calls.withUnsafeBytes { Data($0) }, forKey: .calls)
        try c.encode(tools.withUnsafeBytes { Data($0) }, forKey: .tools)
        try c.encode(turns.withUnsafeBytes { Data($0) }, forKey: .turns)
    }

    private static func rows<Row>(_ data: Data) throws -> [Row] {
        let stride = MemoryLayout<Row>.stride
        guard data.count % stride == 0 else { throw CocoaError(.coderInvalidValue) }
        return [Row](unsafeUninitializedCapacity: data.count / stride) { buffer, count in
            data.copyBytes(to: UnsafeMutableRawBufferPointer(buffer))
            count = data.count / stride
        }
    }
}
