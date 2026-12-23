//
//  WasteFinder.swift
//  TokenWatch
//
//  What costs tokens without earning them. A
//  re-read only counts when nothing changed since the first one, and its size is the real one.
//

import Foundation

nonisolated struct WasteFinding: Identifiable {
    enum Kind: String {
        case rereads, generatedFolders, unusedServers, unusedSkills, unusedAgents, unusedCommands, longInstructions
        case fullContext, longBreaks, longPrompts
    }

    struct Item: Identifiable {
        var id: String { name }
        var name: String
        /// Times read, or tokens for an instructions file. 0 when there is nothing to count.
        var count = 0
        var provider = ProviderType.claude
    }

    var id: Kind { kind }
    var kind: Kind
    /// About how many tokens it cost over the period
    var tokens: Int
    /// Re-reads, servers, skills or files, whatever the kind counts
    var count: Int
    /// Worst first
    var items: [Item]
    /// What to paste, into Claude or into the terminal. Empty for a habit, which nothing can be pasted against.
    var fix: String
    var isCommand: Bool
}

nonisolated enum WasteFinder {
    /// Shorter than this a "never used" says nothing yet
    static let days = 30

    // Tokens per session for what is loaded whether it is used or not
    private static let toolsPerServer = 5
    private static let tokensPerTool = 400
    /// With tool search on, only a tool's name is loaded
    private static let tokensPerDeferredTool = 9
    /// Only when no session says how long the skill's line really is
    private static let tokensPerSkill = 80
    private static let tokensPerAgent = 80
    /// About 200 lines, a healthy CLAUDE.md
    private static let healthyInstructions = 2_600
    private static let longInstructions = 5_200
    /// From here on a session carries more than most tasks need
    private static let fullContext = 200_000
    private static let minimumFullReplies = 50
    /// Smaller than this it hardly matters that the cache is gone
    private static let lostCache = 50_000
    private static let minimumLongBreaks = 3
    private static let minimumRereads = 5
    private static let minimumGeneratedReads = 3
    /// Something added this recently has had no chance to be used
    private static let newItemAge: TimeInterval = 7 * 86_400

    private static let generatedFolders = [
        "node_modules", ".git", "dist", "build", "__pycache__", ".next", ".nuxt", ".output", "coverage",
        ".cache", ".venv", "venv", "DerivedData", "Pods"
    ]

    static func findings(index: UsageLogIndex, home: URL, now: Date = Date()) -> [WasteFinding] {
        let since = now.timeIntervalSince1970 - Double(days) * 86_400
        let used = Usage(index: index, since: since)
        guard !used.sessions.isEmpty else { return [] }
        let sessions = used.sessions.count
        return ([
            used.rereads, used.generatedReads,
            unusedServers(used, sessions: sessions, home: home),
            unusedExtras(.unusedSkills, folder: "skills", used: used.skills.union(used.commands), listed: listedSkills(index),
                         sessions: sessions, home: home, now: now),
            unusedExtras(.unusedAgents, folder: "agents", used: used.agents, sessions: sessions, home: home, now: now),
            unusedExtras(.unusedCommands, folder: "commands", used: used.commands, sessions: sessions, home: home, now: now),
            longInstructions(used, home: home)
        ].compactMap { $0 } + habits(index, since: since)).filter { $0.tokens > 0 }.sorted { $0.tokens > $1.tokens }
    }

    // MARK: - From the sessions

    private struct Usage {
        var sessions = Set<String>()
        /// Folder to how many sessions were opened in it
        var folders: [String: Int] = [:]
        var skills = Set<String>()
        var commands = Set<String>()
        var agents = Set<String>()
        var servers = Set<String>()
        var hasToolSearch = false
        var rereads: WasteFinding?
        var generatedReads: WasteFinding?

        init(index: UsageLogIndex, since: Double) {
            var seen = Set<UInt64>()
            var repeats: [String: (count: Int, tokens: Int)] = [:]
            var generated: [String: (count: Int, tokens: Int)] = [:]

            for file in index.files.sorted(by: { ($0.created, $0.path) < ($1.created, $1.path) }) where file.provider == .claude {
                if !file.isSubagent, let last = file.calls.last?.time, last >= since, sessions.insert(file.session).inserted {
                    folders[file.folder, default: 0] += 1
                }
                // What is in this session's context right now
                var loaded: [String: UInt64] = [:]
                for event in file.tools {
                    let name = file.strings[Int(event.name)]
                    // After a compact the file is gone from the context, so reading it again is no waste
                    if event.kind == .compact { loaded.removeAll(); continue }
                    guard event.time >= since, seen.insert(event.id).inserted else { continue }
                    switch event.kind {
                    case .skill: skills.insert(name)
                    case .command: commands.insert(name)
                    case .agent: agents.insert(name)
                    case .mcp: servers.insert(String(name.dropFirst(5)))
                    case .toolSearch: hasToolSearch = true
                    case .compact, .tool, .edit, .shell, .check, .commit: break
                    case .read:
                        guard event.content != 0 else { continue }
                        if let folder = name.split(separator: "/").dropLast().map(String.init).first(where: WasteFinder.generatedFolders.contains) {
                            generated[folder, default: (0, 0)].count += 1
                            generated[folder]?.tokens += Int(event.tokens)
                        } else if loaded.updateValue(event.content, forKey: "\(name)\n\(event.part)") == event.content {
                            repeats[name, default: (0, 0)].count += 1
                            repeats[name]?.tokens += Int(event.tokens)
                        }
                    }
                }
            }

            if repeats.values.reduce(0, { $0 + $1.count }) >= WasteFinder.minimumRereads {
                rereads = Self.finding(.rereads, repeats, name: { ($0 as NSString).lastPathComponent }, fix: """
                    Do not read a file again when it is already in this conversation and has not changed. \
                    When you need one part of a file, read only those lines.
                    """)
            }
            if generated.values.reduce(0, { $0 + $1.count }) >= WasteFinder.minimumGeneratedReads {
                let names = generated.sorted { $0.value.count > $1.value.count }.map(\.key).joined(separator: ", ")
                generatedReads = Self.finding(.generatedFolders, generated, name: { $0 }, fix:
                    "Do not read or search files in these folders unless I ask for it: \(names).")
            }
        }

        private static func finding(
            _ kind: WasteFinding.Kind, _ counts: [String: (count: Int, tokens: Int)], name: (String) -> String, fix: String
        ) -> WasteFinding {
            // Two files of the same name are one line in the list
            var items: [String: Int] = [:]
            for (key, value) in counts { items[name(key), default: 0] += value.count }
            return WasteFinding(
                kind: kind, tokens: counts.values.reduce(0) { $0 + $1.tokens }, count: counts.values.reduce(0) { $0 + $1.count },
                items: items.map { .init(name: $0, count: $1) }.sorted { ($1.count, $0.name) < ($0.count, $1.name) },
                fix: fix, isCommand: false
            )
        }
    }

    /// What the size of the prompts says, of Claude and Codex
    private static func habits(_ index: UsageLogIndex, since: Double) -> [WasteFinding] {
        var full: [String: (count: Int, tokens: Double)] = [:]
        var codex = Set<String>()
        var breaks: [String: (count: Int, tokens: Double)] = [:]
        var long: [String: (count: Int, tokens: Double)] = [:]
        var titles = index.codexTitles
        var prices: [String: ModelPrices?] = [:]
        var seen = Set<UInt64>()
        for file in index.files.sorted(by: { ($0.created, $0.path) < ($1.created, $1.path) }) {
            if !file.isSubagent, titles[file.session] == nil { titles[file.session] = file.title.isEmpty ? file.firstPrompt : file.title }
            if file.provider == .codex { codex.insert(file.session) }
            var last: UsageCall?
            for call in file.calls {
                defer { last = call }
                guard seen.insert(call.id).inserted, call.time >= since else { continue }
                let model = file.strings[Int(call.model)]
                if prices[model] == nil { prices[model] = .some(ModelPrices.of(model)) }
                guard let price = prices[model] ?? nil else { continue }
                if call.prompt > price.longThreshold {
                    let name = ModelPrices.displayName(model)
                    long[name, default: (0, 0)].count += 1
                    if file.provider == .codex { codex.insert(name) }
                    // As many tokens as the surcharge would buy at the normal price
                    let fresh = Double(call.prompt - Int(call.cacheRead))
                    long[name]?.tokens += (price.longInput - 1) * (fresh + Double(call.cacheRead) * price.cacheRead / price.input)
                }
                if Int(call.cacheRead) > fullContext {
                    full[file.session, default: (0, 0)].count += 1
                    // From the cache a token costs a tenth or less, so it counts for that much here
                    full[file.session]?.tokens += Double(Int(call.cacheRead) - fullContext) * price.cacheRead / price.input
                }
                // The cache is kept for an hour at most. After that everything is paid in full once more.
                if let last, call.time - last.time > 3_600, call.model == last.model,
                   last.prompt > lostCache, Int(call.cacheRead) < last.prompt / 2 {
                    breaks[file.session, default: (0, 0)].count += 1
                    breaks[file.session]?.tokens += Double(min(call.prompt, last.prompt) - Int(call.cacheRead))
                }
            }
        }
        func finding(_ kind: WasteFinding.Kind, _ counts: [String: (count: Int, tokens: Double)], from minimum: Int, isSession: Bool) -> WasteFinding? {
            let count = counts.values.reduce(0) { $0 + $1.count }
            guard count >= minimum else { return nil }
            // Two sessions of the same name are one line
            var items: [String: (count: Int, provider: ProviderType)] = [:]
            for (key, value) in counts {
                let name = isSession ? titles[key] ?? "" : key
                if !name.isEmpty { items[name, default: (0, codex.contains(key) ? .codex : .claude)].count += value.count }
            }
            return WasteFinding(
                kind: kind, tokens: Int(counts.values.reduce(0) { $0 + $1.tokens }), count: count,
                items: items.map { .init(name: $0, count: $1.count, provider: $1.provider) }.sorted { ($1.count, $0.name) < ($0.count, $1.name) }, fix: "", isCommand: false
            )
        }
        return [
            finding(.fullContext, full, from: minimumFullReplies, isSession: true),
            finding(.longBreaks, breaks, from: minimumLongBreaks, isSession: true),
            finding(.longPrompts, long, from: 1, isSession: false)
        ].compactMap { $0 }
    }

    // MARK: - From the setup

    private static func unusedServers(_ used: Usage, sessions: Int, home: URL) -> WasteFinding? {
        func servers(_ value: Any?) -> [String] { Array((value as? [String: Any])?.keys ?? [:].keys) }
        // Servers of one project say nothing about the others, so only the ones loaded everywhere
        let config = json(home.appendingPathComponent(".claude.json"))
        let unused = servers(config?["mcpServers"]).filter { server in
            let name = String(server.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") ? $0 : "_" })
            return !used.servers.contains { $0.hasPrefix(name + "__") }
        }.sorted()
        guard !unused.isEmpty else { return nil }
        let perTool = used.hasToolSearch ? tokensPerDeferredTool : tokensPerTool
        return WasteFinding(
            kind: .unusedServers, tokens: unused.count * toolsPerServer * perTool * sessions, count: unused.count,
            items: unused.map { .init(name: $0) },
            fix: unused.map { "claude mcp remove --scope user \(shell($0))" }.joined(separator: "\n"), isCommand: true
        )
    }

    /// Skills are folders with a SKILL.md, agents are .md files
    private static func unusedExtras(
        _ kind: WasteFinding.Kind, folder: String, used: Set<String>, listed: [String: Int]? = nil,
        sessions: Int, home: URL, now: Date
    ) -> WasteFinding? {
        let root = home.appendingPathComponent(".claude/\(folder)")
        let isSkill = kind == .unusedSkills
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        let unused = entries.filter { entry in
            guard !entry.hasPrefix(".") else { return false }
            let path = root.appendingPathComponent(entry).path
            guard isSkill ? FileManager.default.fileExists(atPath: path + "/SKILL.md") : entry.hasSuffix(".md") else { return false }
            // Of the link itself when it is one: that is when it was added here
            let added = (try? FileManager.default.attributesOfItem(atPath: path))?[.creationDate] as? Date
            if let added, now.timeIntervalSince(added) < newItemAge { return false }
            // Not in the list at all, so it costs nothing
            if let listed, listed[entry] == nil { return false }
            return !used.contains(isSkill ? entry : String(entry.dropLast(3)))
        }.sorted()
        guard !unused.isEmpty else { return nil }
        // Into a folder Claude Code does not load, so it is easy to take back
        let list = unused.map(shell).joined(separator: " ")
        let perSession = unused.reduce(0) { $0 + (listed?[$1] ?? (isSkill ? tokensPerSkill : tokensPerAgent)) }
        return WasteFinding(
            kind: kind, tokens: perSession * sessions, count: unused.count,
            items: unused.map { .init(name: isSkill ? $0 : String($0.dropLast(3))) },
            fix: "cd ~/.claude/\(folder) && mkdir -p ../\(folder)-unused && mv \(list) ../\(folder)-unused/", isCommand: true
        )
    }

    /// The skill list as the newest session got it: name to tokens. Claude Code caps the whole list, so
    /// with many skills most of them are listed by name alone and cost far less than their description.
    private static func listedSkills(_ index: UsageLogIndex) -> [String: Int]? {
        let newest = index.files.filter { $0.provider == .claude && !$0.isSubagent }.sorted { $0.modified > $1.modified }.prefix(10)
        for file in newest {
            guard let handle = FileHandle(forReadingAtPath: file.path) else { continue }
            defer { try? handle.close() }
            // It is among the first things written to a session
            guard let start = try? handle.read(upToCount: 1 << 20) else { continue }
            for line in start.split(separator: UInt8(ascii: "\n")) where line.range(of: Data(#""type":"skill_listing""#.utf8)) != nil {
                guard let record = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      let list = record["attachment"] as? [String: Any],
                      list["type"] as? String == "skill_listing", list["isInitial"] as? Bool == true,
                      let content = list["content"] as? String
                else { continue }
                var tokens: [String: Int] = [:]
                for entry in content.components(separatedBy: "\n- ") {
                    let name = entry.hasPrefix("- ") ? entry.dropFirst(2) : entry[...]
                    tokens[String(name.prefix { $0 != ":" && $0 != "\n" })] = (entry.count + 3) / 4
                }
                return tokens
            }
        }
        return nil
    }

    /// CLAUDE.md goes into every session of its project, the one in the home folder into all of them
    private static func longInstructions(_ used: Usage, home: URL) -> WasteFinding? {
        var files: [(path: String, sessions: Int)] = [(home.appendingPathComponent(".claude/CLAUDE.md").path, used.sessions.count)]
        for (folder, sessions) in used.folders where !folder.isEmpty && folder != home.path {
            files += ["\(folder)/CLAUDE.md", "\(folder)/.claude/CLAUDE.md"].map { ($0, sessions) }
        }
        var tokens = 0
        var items: [WasteFinding.Item] = []
        for file in files {
            let size = ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int ?? 0) / 4
            guard size > longInstructions else { continue }
            tokens += (size - healthyInstructions) * file.sessions
            let folder = ((file.path as NSString).deletingLastPathComponent as NSString).lastPathComponent
            items.append(.init(name: folder == ".claude" ? "~/.claude/CLAUDE.md" : "\(folder)/CLAUDE.md", count: size))
        }
        guard !items.isEmpty else { return nil }
        return WasteFinding(
            kind: .longInstructions, tokens: tokens, count: items.count, items: items.sorted { $0.count > $1.count },
            fix: """
                Shorten this project's CLAUDE.md to under 200 short lines. Remove what you can see from the code itself \
                and move finished history to a file in docs/ that is only read when needed. Keep rules, traps and \
                conventions. Show me what you want to remove before you change it.
                """, isCommand: false
        )
    }

    private static func json(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func shell(_ text: String) -> String {
        let isPlain = text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
        return isPlain ? text : "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
