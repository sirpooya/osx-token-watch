//
//  UsageLogReader.swift
//  TokenWatch
//
//  Reads the session files Claude Code and Codex keep on this Mac.
//

import Foundation

/// Reads one session file from where the last read stopped.
///
/// The logs run to gigabytes and most of it is tool output, so a line is only decoded after a plain
/// byte search says it holds something wanted.
nonisolated struct UsageLogReader {
    private(set) var file: UsageLogFile
    private var stringIndex: [String: Int32]
    private var callIndex: [UInt64: Int]
    /// Read calls still waiting for their result, to learn its size
    private var openReads: [String: Int] = [:]
    /// Only for `prompts(in:)`, the index never keeps any
    private var prompts: [Double: String]?

    /// The first words of every prompt in one file, by its time. Read when someone looks at that session.
    static func prompts(in path: String, provider: ProviderType) -> [Double: String] {
        var reader = UsageLogReader(continuing: UsageLogFile(path: path, provider: provider))
        reader.prompts = [:]
        return reader.readToEnd() ? reader.prompts ?? [:] : [:]
    }

    init(continuing file: UsageLogFile) {
        self.file = file
        stringIndex = Dictionary(file.strings.enumerated().map { ($1, Int32($0)) }, uniquingKeysWith: { a, _ in a })
        callIndex = Dictionary(file.calls.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: - Lines

    /// Reads to the last complete line. False when the file cannot be opened.
    mutating func readToEnd() -> Bool {
        let descriptor = open(file.path, O_RDONLY)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        let compressed = file.isCompressed ? ZstdFile(descriptor: descriptor) : nil
        if file.isCompressed, compressed == nil { return false }

        var capacity = 1 << 20
        var buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: 1)
        defer { buffer.deallocate() }
        var filled = 0

        while true {
            if filled == capacity {
                // One line longer than the buffer
                let bigger = UnsafeMutableRawPointer.allocate(byteCount: capacity * 2, alignment: 1)
                bigger.copyMemory(from: buffer, byteCount: filled)
                buffer.deallocate()
                buffer = bigger
                capacity *= 2
            }
            let count = compressed?.read(into: buffer + filled, capacity: capacity - filled)
                ?? pread(descriptor, buffer + filled, capacity - filled, off_t(file.offset) + off_t(filled))
            guard count > 0 else { return true }
            // Only the new bytes can hold the next line end
            var searchFrom = filled
            filled += count
            var lineStart = 0
            while let end = memchr(buffer + searchFrom, 0x0A, filled - searchFrom) {
                let position = UnsafeRawPointer(end) - UnsafeRawPointer(buffer)
                let line = UnsafeRawBufferPointer(start: buffer + lineStart, count: position - lineStart)
                autoreleasepool {
                    if file.provider == .codex { readCodexLine(line) } else { readClaudeLine(line) }
                }
                lineStart = position + 1
                searchFrom = lineStart
                if searchFrom == filled { break }
            }
            file.offset += UInt64(lineStart)
            filled -= lineStart
            if lineStart > 0 { memmove(buffer, buffer + lineStart, filled) }
        }
    }

    private static func contains(_ line: UnsafeRawBufferPointer, _ needle: StaticString, within limit: Int = .max) -> Bool {
        find(line, needle, within: limit) != nil
    }

    private static func find(_ line: UnsafeRawBufferPointer, _ needle: StaticString, within limit: Int = .max) -> Int? {
        guard let base = line.baseAddress,
              let hit = memmem(base, min(line.count, limit), needle.utf8Start, needle.utf8CodeUnitCount) else { return nil }
        return UnsafeRawPointer(hit) - base
    }

    private static func hasPrefix(_ line: UnsafeRawBufferPointer, _ prefix: StaticString) -> Bool {
        guard let base = line.baseAddress, line.count >= prefix.utf8CodeUnitCount else { return false }
        return memcmp(base, prefix.utf8Start, prefix.utf8CodeUnitCount) == 0
    }

    private static func json(_ line: UnsafeRawBufferPointer) -> [String: Any]? {
        guard let base = line.baseAddress else { return nil }
        let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base), count: line.count, deallocator: .none)
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// The text from `start` to the next `end` byte
    private static func text(_ line: UnsafeRawBufferPointer, from start: Int, to end: UInt8) -> String? {
        guard let base = line.baseAddress, start < line.count,
              let stop = memchr(base + start, Int32(end), min(line.count - start, 300)) else { return nil }
        let count = UnsafeRawPointer(stop) - (base + start)
        return String(decoding: UnsafeRawBufferPointer(start: base + start, count: count), as: UTF8.self)
    }

    // MARK: - Claude Code

    private mutating func readClaudeLine(_ line: UnsafeRawBufferPointer) {
        if Self.hasPrefix(line, "{\"type\":\"") {
            if Self.hasPrefix(line, "{\"type\":\"ai-title\"") {
                if !file.hasOwnTitle, let title = Self.json(line)?["aiTitle"] as? String { file.title = title }
                return
            }
            if Self.hasPrefix(line, "{\"type\":\"custom-title\"") {
                if let title = Self.json(line)?["customTitle"] as? String, !title.isEmpty {
                    file.title = title
                    file.hasOwnTitle = true
                }
                return
            }
            guard Self.hasPrefix(line, "{\"type\":\"assistant\"") || Self.hasPrefix(line, "{\"type\":\"user\"") else { return }
        }

        if Self.contains(line, "\"type\":\"user\"", within: 300) { return readClaudeUserLine(line) }
        if Self.contains(line, "\"attachment\":{", within: 300) { return }
        if Self.contains(line, "\"type\":\"system\"", within: 300) {
            if Self.contains(line, "\"compact_boundary\"", within: 400) {
                addTool(.compact, id: UInt64(file.tools.count), time: lastTime, name: "")
            }
            return
        }
        guard Self.contains(line, "\"type\":\"assistant\""), let entry = Self.json(line),
              entry["type"] as? String == "assistant",
              let message = entry["message"] as? [String: Any],
              let model = message["model"] as? String, model != "<synthetic>",
              let id = (message["id"] ?? entry["requestId"]) as? String,
              let time = Self.date(entry["timestamp"]) else { return }

        noteSession(entry["sessionId"], folder: entry["cwd"], isSubagent: entry["isSidechain"])
        if let usage = message["usage"] as? [String: Any] {
            let written = Self.count(usage["cache_creation_input_tokens"])
            // The hour-long cache costs more to write. An older line has no split: all of it is 5 minutes.
            let hour = min(Self.count((usage["cache_creation"] as? [String: Any])?["ephemeral_1h_input_tokens"]), written)
            add(UsageCall(
                id: Self.hash(id), time: time,
                branch: intern(entry["gitBranch"] as? String ?? ""), model: intern(model),
                input: Self.count(usage["input_tokens"]), output: Self.count(usage["output_tokens"]),
                cacheRead: Self.count(usage["cache_read_input_tokens"]),
                cacheWrite5m: written - hour, cacheWrite1h: hour,
                isFast: usage["speed"] as? String == "fast"
            ))
        }
        for case let block as [String: Any] in message["content"] as? [Any] ?? [] where block["type"] as? String == "tool_use" {
            readClaudeTool(block, time: time)
        }
    }

    private mutating func readClaudeTool(_ block: [String: Any], time: Double) {
        guard let tool = block["name"] as? String, let id = block["id"] as? String else { return }
        let input = block["input"] as? [String: Any] ?? [:]
        switch tool {
        case "Read":
            guard let path = input["file_path"] as? String else { return }
            let part = Self.hash("\(input["offset"] ?? "")|\(input["limit"] ?? "")|\(input["pages"] ?? "")")
            openReads[id] = file.tools.count
            addTool(.read, id: Self.hash(id), time: time, name: path, part: part)
        case "Skill":
            if let name = (input["skill"] ?? input["name"]) as? String { addTool(.skill, id: Self.hash(id), time: time, name: name) }
        case "Agent", "Task":
            if let name = input["subagent_type"] as? String { addTool(.agent, id: Self.hash(id), time: time, name: name) }
        case "ToolSearch":
            addTool(.toolSearch, id: Self.hash(id), time: time, name: "")
        case "Edit", "MultiEdit", "Write", "NotebookEdit":
            guard let path = (input["file_path"] ?? input["notebook_path"]) as? String else { return }
            addTool(.edit, id: Self.hash(id), time: time, name: path, part: tool == "Write" ? 1 : 0)
        case "Bash", "PowerShell":
            addShell(input["command"] as? String ?? "", id: id, time: time)
        default:
            addTool(tool.hasPrefix("mcp__") ? .mcp : .tool, id: Self.hash(id), time: time, name: tool)
        }
    }

    private mutating func readClaudeUserLine(_ line: UnsafeRawBufferPointer) {
        if !openReads.isEmpty, let at = Self.find(line, "\"tool_use_id\":\"", within: 4000),
           let id = Self.text(line, from: at + 15, to: 0x22), let index = openReads.removeValue(forKey: id) {
            let result = Self.toolResult(line, from: at)
            file.tools[index].content = Self.fingerprint(result)
            // A token is about 4 bytes, and Claude Code stops a read at 25,000. An image has its own price.
            let isImage = Self.contains(line, "\"type\":\"image\"", within: at + 4000)
            file.tools[index].tokens = isImage ? 1_500 : Int32(min(result.count / 4, 25_000))
            return
        }
        if Self.contains(line, "\"tool_use_id\":\"", within: 4000) || Self.contains(line, "\"isMeta\":true") { return }
        // Even a long line is decoded when it is a prompt: a pasted picture is in it
        guard line.count < 20_000_000 else { return }
        if let at = Self.find(line, "<command-name>"), let name = Self.text(line, from: at + 14, to: 0x3C) {
            let command = name.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            addTool(.command, id: Self.hash("\(file.path)\(file.tools.count)"), time: lastTime, name: command)
        }
        guard let entry = Self.json(line), entry["isMeta"] as? Bool != true, entry["isCompactSummary"] as? Bool != true,
              let time = Self.date(entry["timestamp"]) else { return }
        let content = (entry["message"] as? [String: Any])?["content"]
        let texts = (content as? String).map { [$0] }
            ?? (content as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
        // In angle brackets is what Claude Code adds itself, except for a slash command
        let prompt = texts.filter { !$0.hasPrefix("<") && !$0.hasPrefix("[Request interrupted") }
        if file.title.isEmpty, file.firstPrompt.isEmpty { notePrompt(prompt.first ?? "") }
        if !prompt.isEmpty || texts.contains(where: { $0.contains("<command-name>") }) {
            startTurn(prompt.joined(separator: "\n"), time: time)
        }
    }

    /// The bytes of a tool's result, up to where its message ends
    private static func toolResult(_ line: UnsafeRawBufferPointer, from start: Int) -> UnsafeRawBufferPointer {
        guard let base = line.baseAddress else { return line }
        var from = start
        while from < line.count, let hit = memmem(base + from, line.count - from, "\"}]}", 4) {
            let end = UnsafeRawPointer(hit) - base
            // A quote inside the text is escaped
            if line[end - 1] != 0x5C { return UnsafeRawBufferPointer(rebasing: line[start..<end]) }
            from = end + 1
        }
        return UnsafeRawBufferPointer(rebasing: line[start...])
    }

    /// Length and a few hundred bytes spread over the text: two versions of a file differ in one or the
    /// other, and hashing every byte would double the time of the scan
    private static func fingerprint(_ bytes: UnsafeRawBufferPointer) -> UInt64 {
        var hash = UInt64(bytes.count) ^ 0xcbf2_9ce4_8422_2325
        // Past the id, which is new every time
        for index in stride(from: 60, to: bytes.count, by: max(1, bytes.count / 400)) {
            hash = (hash ^ UInt64(bytes[index])) &* 0x100_0000_01b3
        }
        return hash
    }

    // MARK: - Codex

    private mutating func readCodexLine(_ line: UnsafeRawBufferPointer) {
        let head = 200
        if Self.contains(line, "\"type\":\"token_usage_record\"", within: head) {
            guard let entry = Self.json(line), let payload = entry["payload"] as? [String: Any],
                  let usage = payload["usage"] as? [String: Any], let time = Self.date(entry["timestamp"]) else { return }
            file.hasReplyRecords = true
            let id = payload["response_id"] as? String ?? "\(file.path)\(file.calls.count)"
            addCodex(usage, id: Self.hash(id), model: payload["model"] as? String ?? file.codexModel, time: time)
        } else if Self.contains(line, "\"payload\":{\"type\":\"token_count\"", within: head) {
            // Older Codex: running totals only. A fork repeats its parent's exactly, so the totals are the id.
            guard !file.hasReplyRecords, let entry = Self.json(line), let time = Self.date(entry["timestamp"]),
                  let info = (entry["payload"] as? [String: Any])?["info"] as? [String: Any],
                  let last = info["last_token_usage"] as? [String: Any],
                  let total = info["total_token_usage"] as? [String: Any] else { return }
            let id = [total, last].map { usage in
                ["input_tokens", "cached_input_tokens", "output_tokens", "reasoning_output_tokens", "total_tokens"]
                    .map { "\(Self.count(usage[$0]))" }.joined(separator: ",")
            }.joined(separator: "|")
            addCodex(last, id: Self.hash(id), model: file.codexModel, time: time)
        } else if Self.contains(line, "\"type\":\"session_meta\"", within: head) {
            // A fork's file goes on to repeat the parent's: only the first one is its own
            guard file.session.isEmpty, let payload = Self.json(line)?["payload"] as? [String: Any] else { return }
            let isSubagent = payload["thread_source"] as? String == "subagent"
            noteSession(isSubagent ? payload["session_id"] ?? payload["id"] : payload["id"], folder: payload["cwd"], isSubagent: isSubagent)
            file.codexBranch = (payload["git"] as? [String: Any])?["branch"] as? String ?? ""
        } else if Self.contains(line, "\"type\":\"turn_context\"", within: head) {
            if let model = (Self.json(line)?["payload"] as? [String: Any])?["model"] as? String { file.codexModel = model }
        } else if Self.contains(line, "\"payload\":{\"type\":\"user_message\"", within: head) {
            guard line.count < 20_000_000, let entry = Self.json(line), let time = Self.date(entry["timestamp"]) else { return }
            let prompt = (entry["payload"] as? [String: Any])?["message"] as? String ?? ""
            if file.firstPrompt.isEmpty { notePrompt(prompt) }
            startTurn(prompt, time: time)
        } else if Self.contains(line, "\"payload\":{\"type\":\"item_completed\"", within: head) {
            readCodexItem(line)
        } else if Self.contains(line, "\"type\":\"custom_tool_call\"", within: head) || Self.contains(line, "\"type\":\"function_call\"", within: head) {
            readCodexTool(line)
        }
    }

    /// What Codex writes once something is finished. Its shell commands are not all here, see `readCodexTool`.
    private mutating func readCodexItem(_ line: UnsafeRawBufferPointer) {
        // The other kinds are long and hold nothing wanted
        let wanted: [StaticString] = [
            "\"item\":{\"type\":\"UserMessage\"", "\"item\":{\"type\":\"FileChange\"", "\"item\":{\"type\":\"McpToolCall\"",
            "\"item\":{\"type\":\"WebSearch\""
        ]
        guard line.count < 20_000_000, wanted.contains(where: { Self.contains(line, $0, within: 400) }), let entry = Self.json(line),
              let item = (entry["payload"] as? [String: Any])?["item"] as? [String: Any], let time = Self.date(entry["timestamp"]) else { return }
        let id = item["id"] as? String ?? ""
        switch item["type"] as? String {
        case "UserMessage":
            let prompt = (item["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
            if file.firstPrompt.isEmpty { notePrompt(prompt) }
            startTurn(prompt, time: time)
        case "FileChange":
            for (path, change) in item["changes"] as? [String: [String: Any]] ?? [:] {
                addTool(.edit, id: Self.hash(id + path), time: time, name: path, part: change["type"] as? String == "add" ? 1 : 0)
            }
        case "McpToolCall":
            addTool(.mcp, id: Self.hash(id), time: time, name: "mcp__\(item["server"] as? String ?? "")__\(item["tool"] as? String ?? "")")
        case "WebSearch":
            addTool(.tool, id: Self.hash(id), time: time, name: "WebSearch")
        default: break
        }
    }

    private mutating func readCodexTool(_ line: UnsafeRawBufferPointer) {
        guard line.count < 2_000_000, let entry = Self.json(line), let call = entry["payload"] as? [String: Any],
              let tool = call["name"] as? String, let time = Self.date(entry["timestamp"]) else { return }
        let id = (call["id"] ?? call["call_id"]) as? String ?? "\(file.path)\(file.tools.count)"
        let input = (call["input"] ?? call["arguments"]) as? String ?? ""
        switch tool {
        case "exec":
            // A small program that calls the tools. Its other calls are recorded as finished items.
            for (place, command) in Self.commands(inProgram: input).enumerated() { addShell(command, id: "\(id)/\(place)", time: time) }
        case "exec_command", "shell", "shell_command":
            let values = (try? JSONSerialization.jsonObject(with: Data(input.utf8))) as? [String: Any]
            let command = values?["cmd"] ?? values?["command"]
            addShell(command as? String ?? (command as? [String])?.last ?? "", id: id, time: time)
        case "apply_patch":
            for row in input.split(separator: "\n") {
                for (mark, isNew) in [("*** Update File: ", false), ("*** Add File: ", true)] where row.hasPrefix(mark) {
                    let path = String(row.dropFirst(mark.count))
                    addTool(.edit, id: Self.hash(id + path), time: time, name: path, part: isNew ? 1 : 0)
                }
            }
        case "spawn_agent":
            addTool(.agent, id: Self.hash(id), time: time, name: "")
        default: break
        }
    }

    /// The text after every `cmd:`. By hand, a regular expression took a tenth of the scan.
    private static func commands(inProgram program: String) -> [String] {
        let bytes = Array(program.utf8)
        let key = Array("cmd".utf8)
        func isWord(_ byte: UInt8) -> Bool { byte == 0x5F || byte >= 0x30 && byte <= 0x39 || byte | 0x20 >= 0x61 && byte | 0x20 <= 0x7A }
        func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || byte >= 0x09 && byte <= 0x0D }

        var commands: [String] = []
        var index = 0
        while index + key.count < bytes.count {
            guard bytes[index] == key[0], bytes[index + 1] == key[1], bytes[index + 2] == key[2], index == 0 || !isWord(bytes[index - 1]) else {
                index += 1
                continue
            }
            index += key.count
            while index < bytes.count, isSpace(bytes[index]) { index += 1 }
            guard index < bytes.count, bytes[index] == 0x3A else { continue }
            index += 1
            while index < bytes.count, isSpace(bytes[index]) { index += 1 }
            guard index < bytes.count, [0x22, 0x27, 0x60].contains(bytes[index]) else { continue }
            let quote = bytes[index]
            let start = index
            index += 1
            while index < bytes.count, bytes[index] != quote { index += bytes[index] == 0x5C ? 2 : 1 }
            guard index < bytes.count else { break }
            index += 1
            if quote == 0x22, let plain = (try? JSONSerialization.jsonObject(with: Data(bytes[start..<index]), options: .fragmentsAllowed)) as? String {
                commands.append(plain)
            } else {
                commands.append(String(decoding: bytes[(start + 1)..<(index - 1)], as: UTF8.self).replacingOccurrences(of: "\\n", with: "\n"))
            }
        }
        return commands
    }

    private mutating func addCodex(_ usage: [String: Any], id: UInt64, model: String, time: Double) {
        // OpenAI counts cached tokens inside the input, Anthropic does not
        let cached = Self.count(usage["cached_input_tokens"])
        let fresh = max(0, Self.count(usage["input_tokens"]) - cached)
        let written = min(Self.count(usage["cache_write_input_tokens"]), fresh)
        let output = Self.count(usage["output_tokens"])
        guard fresh + cached + output > 0 else { return }
        add(UsageCall(id: id, time: time, branch: intern(file.codexBranch), model: intern(model),
                      input: fresh - written, output: output, cacheRead: cached,
                      cacheWrite5m: written, cacheWrite1h: 0, isFast: false))
    }

    // MARK: - Collecting

    private var lastTime: Double { file.calls.last?.time ?? file.created }

    private mutating func add(_ call: UsageCall) {
        if let index = callIndex[call.id] {
            // The last line of a reply has the final counts, the first one its time
            let time = file.calls[index].time
            file.calls[index] = call
            file.calls[index].time = time
        } else {
            callIndex[call.id] = file.calls.count
            file.calls.append(call)
        }
    }

    private mutating func addTool(_ kind: UsageToolEvent.Kind, id: UInt64, time: Double, name: String, part: UInt64 = 0) {
        file.tools.append(UsageToolEvent(id: id, time: time, kind: kind, name: intern(name), part: part))
    }

    private mutating func addShell(_ command: String, id: String, time: Double) {
        addTool(.tool, id: Self.hash(id), time: time, name: "Bash")
        let commands = ShellCommand.all(in: command)
        // One line that runs grep three times used it once
        for name in Set(commands.map(\.name)).sorted() { addTool(.shell, id: Self.hash("\(id)/\(name)"), time: time, name: name) }
        if commands.contains(where: { !$0.isLookup }) { addTool(.check, id: Self.hash("\(id)/check"), time: time, name: "") }
        if commands.contains(where: \.isCommit) { addTool(.commit, id: Self.hash("\(id)/commit"), time: time, name: "") }
    }

    private mutating func startTurn(_ prompt: String, time: Double) {
        if prompts != nil {
            prompts?[time] = String(prompt.prefix(400)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        // Nothing came of the last one, or Codex wrote the same prompt twice
        if let last = file.turns.last, last.firstCall == file.calls.count, last.firstTool == file.tools.count { file.turns.removeLast() }
        file.turns.append(UsageTurn(time: time, firstCall: file.calls.count, firstTool: file.tools.count, prompt: prompt))
    }

    private mutating func noteSession(_ session: Any?, folder: Any?, isSubagent: Any?) {
        if file.session.isEmpty, let session = session as? String { file.session = session }
        if file.folder.isEmpty, let folder = folder as? String { file.folder = folder }
        if isSubagent as? Bool == true { file.isSubagent = true }
    }

    private mutating func notePrompt(_ text: String) {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        file.firstPrompt = String(line.prefix(80))
    }

    private mutating func intern(_ string: String) -> Int32 {
        if let index = stringIndex[string] { return index }
        let index = Int32(file.strings.count)
        file.strings.append(string)
        stringIndex[string] = index
        return index
    }

    // MARK: - Values

    private static func count(_ value: Any?) -> Int32 {
        Int32(clamping: max(0, (value as? NSNumber)?.int64Value ?? 0))
    }

    /// Same on every launch, unlike Swift's own `Hasher` (FNV-1a)
    static func hash(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return hash
    }

    /// "2026-12-23T10:15:30.123Z", always UTC. By hand, `ISO8601DateFormatter` took a third of the scan.
    static func date(_ value: Any?) -> Double? {
        guard let text = value as? String else { return nil }
        var numbers = [0, 0, 0, 0, 0, 0]
        var index = 0
        var digits = 0
        for byte in text.utf8 {
            if byte >= 48, byte <= 57 {
                numbers[index] = numbers[index] * 10 + Int(byte - 48)
                digits += 1
            } else {
                index += 1
                if index == 6 { break }
            }
        }
        guard digits >= 14, numbers[1] >= 1, numbers[1] <= 12 else { return nil }
        // Days since 1970 from a civil date
        let year = numbers[1] <= 2 ? numbers[0] - 1 : numbers[0]
        let era = year / 400
        let yearOfEra = year - era * 400
        let dayOfYear = (153 * (numbers[1] + (numbers[1] > 2 ? -3 : 9)) + 2) / 5 + numbers[2] - 1
        let days = era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468
        return Double(days * 86_400 + numbers[3] * 3600 + numbers[4] * 60 + numbers[5])
    }
}
