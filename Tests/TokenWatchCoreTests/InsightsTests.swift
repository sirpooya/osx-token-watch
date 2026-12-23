import libzstd
import XCTest
@testable import TokenWatchCore

final class InsightsTests: XCTestCase {
    private var home: URL!
    private let now = Date()

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: home)
    }

    // MARK: - Helpers

    private func stamp(_ secondsAgo: Double) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: now.addingTimeInterval(-secondsAgo))
    }

    private func reply(_ id: String, session: String = "s1", ago: Double = 60, output: Int = 100, model: String = "claude-opus-5-5",
                       branch: String = "main", content: String = "[]", sidechain: Bool = false) -> String {
        """
        {"parentUuid":"p","isSidechain":\(sidechain),"message":{"model":"\(model)","id":"\(id)","type":"message","role":"assistant","content":\(content),"usage":{"input_tokens":1000,"cache_creation_input_tokens":3000,"cache_read_input_tokens":10000,"output_tokens":\(output),"cache_creation":{"ephemeral_1h_input_tokens":2000,"ephemeral_5m_input_tokens":1000}}},"type":"assistant","timestamp":"\(stamp(ago))","cwd":"/tmp/none/app","sessionId":"\(session)","gitBranch":"\(branch)"}
        """
    }

    private func read(_ id: String, path: String) -> String {
        #"[{"type":"tool_use","id":"\#(id)","name":"Read","input":{"file_path":"\#(path)"}}]"#
    }

    private func result(_ id: String, _ text: String) -> String {
        #"{"parentUuid":"p","isSidechain":false,"type":"user","message":{"role":"user","content":[{"tool_use_id":"\#(id)","type":"tool_result","content":"\#(text)"}]},"uuid":"\#(UUID().uuidString)"}"#
    }

    @discardableResult
    private func write(_ lines: [String], to path: String, end: String = "\n") throws -> URL {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (lines.joined(separator: "\n") + end).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func index() -> UsageLogIndex {
        var index = UsageLogIndex()
        _ = index.update(home: home) { _ in }
        return index
    }

    private func report(_ index: UsageLogIndex) -> InsightsReport {
        InsightsReport(index: index, since: now.addingTimeInterval(-86_400))
    }

    private func prompt(_ text: String, session: String = "s1", ago: Double = 90) -> String {
        """
        {"parentUuid":"p","isSidechain":false,"type":"user","message":{"role":"user","content":"\(text)"},"uuid":"\(UUID().uuidString)","timestamp":"\(stamp(ago))","cwd":"/tmp/none/app","sessionId":"\(session)"}
        """
    }

    private func tool(_ name: String, _ id: String, _ input: String) -> String {
        #"[{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":{\#(input)}}]"#
    }

    private func codexLine(_ type: String, _ payload: String) -> String {
        #"{"timestamp":"\#(stamp(60))","type":"\#(type)","payload":{\#(payload)}}"#
    }

    // MARK: - Prompts and tools

    func testShellCommands() {
        func names(_ line: String) -> [String] { ShellCommand.all(in: line).map(\.name) }
        XCTAssertEqual(names("cd app && FOO=1 sudo git -C ../b commit -m 'x; rm y' | tail -5; echo done"), ["git", "tail", "echo"])
        XCTAssertTrue(ShellCommand.all(in: "git -C ../b commit -m x")[0].isCommit)
        XCTAssertFalse(ShellCommand.all(in: "git log --grep commit")[0].isCommit)
        // What a script holds is not run by the shell
        XCTAssertEqual(names("python3 - <<'EOF'\nimport os\nEOF\nls"), ["python3", "ls"])
        XCTAssertEqual(names("node -e \"\nimport x\nfoo\n\" && make"), ["node", "make"])
        XCTAssertEqual(names("for f in a b; do /usr/bin/wc -l $f; done 2>&1"), ["wc"])
    }

    func testKindsOfWork() {
        func kind(_ text: String, _ tools: ToolsUsed) -> WorkKind { UsageTurn(time: 0, firstCall: 0, firstTool: 0, prompt: text).kind(tools) }
        XCTAssertEqual(kind("add error handling", [.edit]), .feature)
        XCTAssertEqual(kind("fix the new screen", [.edit]), .debugging)
        XCTAssertEqual(kind("run the tests", [.shell]), .testing)
        XCTAssertEqual(kind("commit and push all", [.shell]), .git)
        XCTAssertEqual(kind("این دکمه رو اضافه کن", [.edit]), .feature)
        XCTAssertEqual(kind("where is it", [.read]), .research)
        XCTAssertEqual(kind("ok", []), .chat)
        XCTAssertEqual(kind("ok", [.agent, .edit]), .delegation)
    }

    func testAFileEditedAgainAfterACheckIsNotRightFirstTime() throws {
        let edit = #""file_path":"/a/x.swift""#
        try write([
            prompt("add a button", ago: 100),
            reply("m1", ago: 90, content: tool("Edit", "t1", edit)),
            reply("m2", ago: 80, content: tool("Bash", "t2", #""command":"swift test && git commit -m x""#)),
            reply("m3", ago: 70, content: tool("Edit", "t3", edit)),
            prompt("rename it", ago: 60),
            reply("m4", ago: 50, content: tool("Edit", "t4", edit)),
            reply("m5", ago: 45, content: tool("Bash", "t5", #""command":"grep x y""#)),
            reply("m6", ago: 40, content: tool("Edit", "t6", edit))
        ], to: ".claude/projects/a/s1.jsonl")
        let report = report(index())
        XCTAssertEqual(report.work.prompts, 2)
        XCTAssertEqual(report.work.edited, 2)
        // The second one only looked something up in between
        XCTAssertEqual(report.work.firstTry, 1)
        XCTAssertEqual(try XCTUnwrap(report.work.firstEdit), 10, accuracy: 1.01)
        XCTAssertEqual(report.work.commits, 1)
        XCTAssertEqual(report.work.files.map(\.edits), [4])
        XCTAssertEqual(Set(report.kinds.map(\.id)), ["feature", "refactoring"])
        XCTAssertEqual(report.tools.map { "\($0.name) \($0.total)" }, ["Edit 4", "Bash 2"])
        XCTAssertEqual(Set(report.commands.map(\.name)), ["swift", "git", "grep"])
        XCTAssertEqual(report.hours.joined().reduce(0, +), report.total.cost, accuracy: 1e-9)
        XCTAssertEqual(report.kinds.reduce(0) { $0 + $1.amount.cost }, report.total.cost, accuracy: 1e-9)
    }

    func testAResumedSessionDoesNotCountItsPromptsAgain() throws {
        let start = [prompt("add a button"), reply("m1", content: tool("Bash", "t1", #""command":"make""#))]
        try write(start, to: ".claude/projects/a/s1.jsonl")
        Thread.sleep(forTimeInterval: 0.02)
        try write(start + [prompt("go on", session: "s2", ago: 50), reply("m2", session: "s2", ago: 40)], to: ".claude/projects/a/s2.jsonl")
        let report = report(index())
        XCTAssertEqual(report.work.prompts, 2)
        XCTAssertEqual(report.tools.map(\.total), [1])
    }

    func testCodexPromptsAndTools() throws {
        try write([
            codexLine("session_meta", #""id":"c1","cwd":"/tmp/none/app""#),
            codexLine("event_msg", #""type":"item_completed","item":{"type":"UserMessage","id":"item-1","content":[{"type":"text","text":"fix the crash"}]}"#),
            codexLine("response_item", #""type":"custom_tool_call","id":"x1","name":"exec","input":"await tools.exec_command({cmd:\"rg foo\\nmake test\"})""#),
            codexLine("event_msg", #""type":"item_completed","item":{"type":"FileChange","id":"x2","changes":{"/a/y.js":{"type":"update"}}}"#),
            codexLine("event_msg", #""type":"item_completed","item":{"type":"McpToolCall","id":"x3","server":"figma","tool":"get"}"#),
            codexLine("token_usage_record", #""response_id":"r1","model":"gpt-6","usage":{"input_tokens":10,"output_tokens":5}"#)
        ], to: ".codex/sessions/2026/12/22/rollout-c1.jsonl")
        let report = report(index())
        XCTAssertEqual(report.kinds.map(\.id), ["debugging"])
        XCTAssertEqual(Set(report.tools.map(\.name)), ["Bash", "Edit", "figma"])
        XCTAssertEqual(Set(report.commands.map(\.name)), ["rg", "make"])
        XCTAssertEqual(report.work.files.map(\.path), ["/a/y.js"])
    }

    func testComparisonNeedsLogsThatReachBack() throws {
        try write([reply("m1", ago: 3 * 3600), reply("m2", ago: 60), reply("m3", ago: 50)], to: ".claude/projects/a/s1.jsonl")
        let index = index()
        let hour = now.addingTimeInterval(-3600)
        let before = InsightsReport(index: index, since: now.addingTimeInterval(-4 * 3600), until: hour)
        let comparison = UsageComparison(now: InsightsReport(index: index, since: hour), before: before)
        XCTAssertEqual(before.replies, 1)
        XCTAssertEqual(comparison.projects.map(\.name), ["app"])
        XCTAssertEqual(comparison.projects[0].now, comparison.cost * 2, accuracy: 1e-9)
        // One old session is not a whole earlier period
        XCTAssertFalse(UsageComparison.isPossible(index, from: hour, for: [.claude]))
        for number in 2...3 { try write([reply("o\(number)", ago: 2 * 3600)], to: ".claude/projects/a/s\(number).jsonl") }
        XCTAssertTrue(UsageComparison.isPossible(self.index(), from: hour, for: [.claude]))
    }

    func testNoComparisonWithDaysClaudeCodeDeleted() throws {
        for number in 1...3 { try write([reply("m\(number)", ago: 50 * 86_400)], to: ".claude/projects/a/s\(number).jsonl") }
        func isPossible(_ index: UsageLogIndex, days: Double) -> Bool {
            UsageComparison.isPossible(index, from: now.addingTimeInterval(-days * 86_400), for: [.claude])
        }
        // First read today: sessions of 31 days ago can be gone already
        XCTAssertTrue(isPossible(index(), days: 29))
        XCTAssertFalse(isPossible(index(), days: 31))

        // Read since 20 days ago, and what was known then is saved with it
        var index = UsageLogIndex()
        _ = index.update(home: home, now: now.addingTimeInterval(-20 * 86_400)) { _ in }
        let saved = home.appendingPathComponent("insights.plist")
        try index.save(to: saved)
        index = UsageLogIndex.load(from: saved)
        _ = index.update(home: home, now: now) { _ in }
        XCTAssertTrue(isPossible(index, days: 49))
        XCTAssertFalse(isPossible(index, days: 51))

        // More than 30 days without a reading: some were deleted in between
        index = UsageLogIndex()
        _ = index.update(home: home, now: now.addingTimeInterval(-40 * 86_400)) { _ in }
        _ = index.update(home: home, now: now) { _ in }
        XCTAssertFalse(isPossible(index, days: 31))
    }

    func testActiveDaysAndStreak() {
        func week(_ tokens: [Int]) -> ActivityLog.Week {
            ActivityLog.Week(start: now, days: tokens.map { ActivityLog.Day(date: now, tokens: $0 > 0 ? [.claude: $0] : [:]) })
        }
        // Today without use yet does not end it
        let active = ActivityLog.active(in: [week([1, 0, 0, 0, 0, 0, 5]), week([2, 3, 0])])
        XCTAssertEqual(active.days, 4)
        XCTAssertEqual(active.streak, 3)
    }

    // MARK: - Counting

    func testReplyWrittenOnSeveralLinesCountsOnceWithItsLastFigures() throws {
        try write([reply("m1", output: 5), reply("m1", output: 100)], to: ".claude/projects/a/s1.jsonl")
        let report = report(index())
        XCTAssertEqual(report.total.output, 100)
        XCTAssertEqual(report.sessions.first?.replies, 1)
        // 1000 in at $4, 1000 written for 5 minutes at $5, 2000 for an hour at $8, 10000 read at $0.20, 100 out at $20
        XCTAssertEqual(report.total.cost, 0.004 + 0.005 + 0.016 + 0.002 + 0.002, accuracy: 1e-9)
    }

    func testCopiedHistoryBelongsToTheFirstSession() throws {
        try write([reply("m1")], to: ".claude/projects/a/s1.jsonl")
        Thread.sleep(forTimeInterval: 0.02)
        try write([reply("m1", session: "s2"), reply("m2", session: "s2")], to: ".claude/projects/a/s2.jsonl")
        let report = report(index())
        XCTAssertEqual(report.sessions.map(\.replies), [1, 1])
        XCTAssertEqual(report.total.output, 200)
    }

    func testOneProjectAloneAndWithoutWhatItCopied() throws {
        try write([reply("m1")], to: ".claude/projects/a/s1.jsonl")
        Thread.sleep(forTimeInterval: 0.02)
        // Another project, that starts with a copy of the first one's reply
        let other = [reply("m1", session: "s2"), reply("m2", session: "s2", output: 7)]
            .map { $0.replacingOccurrences(of: "/tmp/none/app", with: "/tmp/none/other") }
        try write(other, to: ".claude/projects/b/s2.jsonl")
        let index = index()
        let since = now.addingTimeInterval(-86_400)
        let report = InsightsReport(index: index, since: since, project: "/tmp/none/other")
        XCTAssertEqual(report.projects.map(\.name), ["other"])
        XCTAssertEqual(report.sessions.map(\.id), ["s2"])
        XCTAssertEqual(report.total.output, 7)
        XCTAssertEqual(InsightsReport(index: index, since: since).total.output, 107)
    }

    func testSubagentCountsForItsSession() throws {
        try write([reply("m1")], to: ".claude/projects/a/s1.jsonl")
        try write([reply("m2", sidechain: true)], to: ".claude/projects/a/s1/subagents/agent-1.jsonl")
        let session = try XCTUnwrap(report(index()).sessions.first)
        XCTAssertEqual(session.replies, 2)
        XCTAssertEqual(session.subagentCost, session.amount.cost / 2, accuracy: 1e-9)
    }

    func testOldRepliesAndUnknownPrices() throws {
        try write([reply("m1", ago: 3 * 86_400), reply("m2", model: "claude-next-9")], to: ".claude/projects/a/s1.jsonl")
        let report = report(index())
        XCTAssertEqual(report.total.cost, 0)
        XCTAssertEqual(report.total.unpriced, 14_100)
        XCTAssertEqual(report.total.tokens, 14_100)
    }

    func testHoursAndSessionTimeline() throws {
        try write([reply("m1", ago: 7_200), reply("m2", ago: 7_100), reply("m3", ago: 0)], to: ".claude/projects/a/s1.jsonl")
        let report = InsightsReport(index: index(), since: now.addingTimeInterval(-86_400), byHour: true)
        XCTAssertGreaterThanOrEqual(report.days.count, 2)
        XCTAssertEqual(report.days.reduce(0) { $0 + $1.cost }, report.total.cost, accuracy: 1e-9)
        XCTAssertEqual(report.replies, 3)
        let steps = try XCTUnwrap(report.sessions.first).steps(4)
        XCTAssertEqual(steps[0], report.total.cost * 2 / 3, accuracy: 1e-9)
        XCTAssertEqual(steps[1] + steps[2], 0)
        XCTAssertEqual(steps[3], report.total.cost / 3, accuracy: 1e-9)
        XCTAssertEqual(report.projects[0].costs[.claude] ?? 0, report.total.cost, accuracy: 1e-9)
    }

    // MARK: - Reading on

    func testOnlyTheNewPartIsReadAndAHalfWrittenLineWaits() throws {
        let second = reply("m2")
        let url = try write([reply("m1"), String(second.prefix(200))], to: ".claude/projects/a/s1.jsonl", end: "")
        var index = index()
        XCTAssertEqual(report(index).sessions.first?.replies, 1)

        let saved = home.appendingPathComponent("saved.plist")
        try index.save(to: saved)
        index = UsageLogIndex.load(from: saved)
        XCTAssertEqual(report(index).sessions.first?.replies, 1)

        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((second.dropFirst(200) + "\n").utf8))
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(5)], ofItemAtPath: url.path)
        XCTAssertTrue(index.update(home: home) { _ in })
        XCTAssertEqual(report(index).sessions.first?.replies, 2)
        XCTAssertFalse(index.update(home: home) { _ in })
    }

    func testTheLastDaysCanBeReadFirstAndTheRestAfter() throws {
        try write([reply("a")], to: ".claude/projects/p/new.jsonl")
        let old = try write([reply("b", session: "s2", ago: 20 * 86_400)], to: ".claude/projects/p/old.jsonl")
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-20 * 86_400)], ofItemAtPath: old.path)

        var index = UsageLogIndex()
        XCTAssertTrue(index.update(home: home, recent: now.addingTimeInterval(-7 * 86_400)) { _ in })
        XCTAssertEqual(index.files.map(\.session), ["s1"])
        XCTAssertTrue(index.update(home: home) { _ in })
        XCTAssertEqual(Set(index.files.map(\.session)), ["s1", "s2"])
        XCTAssertEqual(index.files.flatMap(\.calls).count, 2)
    }

    func testAnOlderIndexIsShownAndThenReadAgain() throws {
        try write([reply("a")], to: ".claude/projects/p/s1.jsonl")
        let gone = try write([reply("b", session: "s2")], to: ".claude/projects/p/s2.jsonl")
        let saved = home.appendingPathComponent("insights.plist")
        try index().save(to: saved)
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: saved), format: nil) as? [String: Any])
        plist["version"] = 1
        plist["files"] = try XCTUnwrap(plist["files"] as? [[String: Any]]).map { $0.filter { $0.key != "turns" } }
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: saved)
        try FileManager.default.removeItem(at: gone)

        var index = UsageLogIndex.load(from: saved)
        XCTAssertEqual(report(index).sessions.count, 2)
        XCTAssertTrue(index.update(home: home) { _ in })
        // Read again without doubling, and what is gone from the disk stays
        XCTAssertEqual(index.files.flatMap(\.calls).count, 2)
        XCTAssertFalse(index.update(home: home) { _ in })
    }

    func testCommandsInACodexProgram() throws {
        let programs = [
            #"await run({cmd: 'git status'}); x({mycmd: "ls", cmd :`make "a"`})"#, #"run({cmd:"swift test\nrg \"x\""})"#, "cmd", "cmd:", #"cmd:"never closed"#
        ]
        try write([codexLine("session_meta", #""id":"c1","cwd":"/tmp/none/app""#)] + programs.enumerated().map { number, program in
            let input = String(decoding: try JSONSerialization.data(withJSONObject: program, options: .fragmentsAllowed), as: UTF8.self)
            return codexLine("response_item", #""type":"custom_tool_call","id":"x\#(number)","name":"exec","input":\#(input)"#)
        }, to: ".codex/sessions/c.jsonl")
        let file = index().files[0]
        XCTAssertEqual(file.tools.filter { $0.kind == .shell }.map { file.strings[Int($0.name)] }, ["git", "make", "rg", "swift"])
    }

    func testTitles() throws {
        try write([reply("m1"), #"{"type":"custom-title","customTitle":"Mine","sessionId":"s1"}"#,
                   #"{"type":"ai-title","aiTitle":"Generated","sessionId":"s1"}"#], to: ".claude/projects/a/s1.jsonl")
        XCTAssertEqual(report(index()).sessions.first?.title, "Mine")
    }

    // MARK: - Codex

    func testCodexCachedInputIsNotCountedTwiceAndForksAreNot() throws {
        let meta = { (id: String) in #"{"timestamp":"\#(self.stamp(90))","type":"session_meta","payload":{"id":"\#(id)","session_id":"\#(id)","cwd":"/tmp/none/game","thread_source":"user"}}"# }
        let usage = #"{"timestamp":"\#(stamp(60))","ordinal":9,"type":"token_usage_record","payload":{"response_id":"r1","model":"gpt-6.2-sol","usage":{"input_tokens":1000,"cached_input_tokens":800,"cache_write_input_tokens":0,"output_tokens":50}}}"#
        // The same reply again as a running total, which newer files repeat
        let total = #"{"timestamp":"\#(stamp(60))","ordinal":10,"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":1050},"last_token_usage":{"input_tokens":1000,"cached_input_tokens":800,"output_tokens":50}}}}"#
        try write([meta("c1"), usage, total], to: ".codex/sessions/2026/rollout-1.jsonl")
        Thread.sleep(forTimeInterval: 0.02)
        try write([meta("c2"), usage], to: ".codex/sessions/2026/rollout-2.jsonl")
        let report = report(index())
        XCTAssertEqual(report.total.input, 200)
        XCTAssertEqual(report.total.cacheRead, 800)
        XCTAssertEqual(report.sessions.map(\.id), ["c1"])
        XCTAssertEqual(report.projects.map(\.name), ["game"])
    }

    // MARK: - Prices and dates

    func testModelNames() {
        XCTAssertEqual(ModelPrices.displayName("claude-opus-5-6"), "Opus 5.6")
        XCTAssertEqual(ModelPrices.displayName("claude-haiku-4-5-20251001"), "Haiku 4.5")
        XCTAssertEqual(ModelPrices.displayName("claude-opus-5-5[1m]"), "Opus 5.5")
        XCTAssertEqual(ModelPrices.displayName("gpt-6.2-sol"), "GPT-6.2 Sol")
        XCTAssertNotNil(ModelPrices.of("claude-haiku-4-5-20251001"))
        XCTAssertNil(ModelPrices.of("claude-next-9"))
    }

    func testDates() {
        for text in ["2026-02-28T23:59:59.123Z", "2024-02-29T00:00:00.000Z", "2026-12-31T12:30:45Z"] {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = text.contains(".") ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
            XCTAssertEqual(UsageLogReader.date(text), formatter.date(from: text)!.timeIntervalSince1970.rounded(.down))
        }
        XCTAssertNil(UsageLogReader.date("soon"))
        XCTAssertNil(UsageLogReader.date(nil))
    }

    // MARK: - Waste

    func testOnlyAnUnchangedRereadIsWaste() throws {
        var lines: [String] = []
        for number in 1...8 {
            lines.append(reply("a\(number)", content: read("toolu_a\(number)", path: "/x/same.swift")))
            lines.append(result("toolu_a\(number)", "always the same text, long enough to be looked at past the id of the call \\\"}]} and on"))
            lines.append(reply("b\(number)", content: read("toolu_b\(number)", path: "/x/changing.png")))
            lines.append(result("toolu_b\(number)", String(repeating: "new ", count: 30 + number)))
        }
        try write(lines, to: ".claude/projects/a/s1.jsonl")
        let finding = try XCTUnwrap(WasteFinder.findings(index: index(), home: home, now: now).first { $0.kind == .rereads })
        XCTAssertEqual(finding.count, 7)
        XCTAssertEqual(finding.items.map(\.name), ["same.swift"])
        XCTAssertGreaterThan(finding.tokens, 0)
    }

    func testUnusedServersAndSkills() throws {
        let used = #"[{"type":"tool_use","id":"t1","name":"mcp__my_docs__find","input":{}},{"type":"tool_use","id":"t2","name":"Skill","input":{"skill":"used"}}]"#
        try write([reply("m1", content: used)], to: ".claude/projects/a/s1.jsonl")
        try write([#"{"mcpServers":{"my docs":{},"idle":{}}}"#], to: ".claude.json")
        for skill in ["used", "it's idle", "fresh"] {
            let file = try write(["x"], to: ".claude/skills/\(skill)/SKILL.md")
            let age: Double = skill == "fresh" ? 1 : 20
            try FileManager.default.setAttributes([.creationDate: now.addingTimeInterval(-age * 86_400)],
                                                  ofItemAtPath: file.deletingLastPathComponent().path)
        }
        let findings = WasteFinder.findings(index: index(), home: home, now: now)
        XCTAssertEqual(findings.first { $0.kind == .unusedServers }?.items.map(\.name), ["idle"])
        let skills = try XCTUnwrap(findings.first { $0.kind == .unusedSkills })
        XCTAssertEqual(skills.items.map(\.name), ["it's idle"])
        XCTAssertTrue(skills.fix.contains(#"'it'\''s idle'"#))
        XCTAssertEqual(skills.tokens, 80)
    }

    func testSkillsCostWhatTheirLineInTheListCosts() throws {
        let list = #"{"type":"attachment","attachment":{"type":"skill_listing","isInitial":true,"content":"- long: \#(String(repeating: "x", count: 392))\n- short"}}"#
        try write([list, reply("m1")], to: ".claude/projects/a/s1.jsonl")
        for skill in ["long", "short", "hidden"] {
            let file = try write(["x"], to: ".claude/skills/\(skill)/SKILL.md")
            try FileManager.default.setAttributes([.creationDate: now.addingTimeInterval(-20 * 86_400)],
                                                  ofItemAtPath: file.deletingLastPathComponent().path)
        }
        let skills = try XCTUnwrap(WasteFinder.findings(index: index(), home: home, now: now).first { $0.kind == .unusedSkills })
        XCTAssertEqual(skills.items.map(\.name), ["long", "short"])
        XCTAssertEqual(skills.tokens, 100 + 2)
    }

    func testHabitsAreFoundAndHaveNothingToPaste() throws {
        func big(_ id: String, session: String, ago: Double, read: Int, fresh: Int, model: String = "claude-opus-5-5") -> String {
            reply(id, session: session, ago: ago, model: model)
                .replacingOccurrences(of: "\"cache_read_input_tokens\":10000", with: "\"cache_read_input_tokens\":\(read)")
                .replacingOccurrences(of: "\"input_tokens\":1000,", with: "\"input_tokens\":\(fresh),")
        }
        // 60 replies that each carry 300K tokens
        try write([prompt("long talk")] + (0..<60).map { big("f\($0)", session: "s1", ago: 3_000 - Double($0), read: 300_000, fresh: 1) },
                  to: ".claude/projects/a/s1.jsonl")
        // Three breaks of two hours, with nothing left in the cache afterwards
        try write([prompt("many breaks", session: "s2", ago: 40_000)] + (0..<4).map {
            big("b\($0)", session: "s2", ago: 30_000 - Double($0) * 7_200, read: 0, fresh: 90_000)
        }, to: ".claude/projects/a/s2.jsonl")
        let findings = WasteFinder.findings(index: index(), home: home, now: now)
        let full = try XCTUnwrap(findings.first { $0.kind == .fullContext })
        XCTAssertEqual(full.count, 60)
        XCTAssertEqual(full.items.map(\.name), ["long talk"])
        // From the cache a token of Opus 5.5 costs a twentieth
        XCTAssertEqual(full.tokens, 60 * 100_000 / 20)
        XCTAssertTrue(full.fix.isEmpty)
        let breaks = try XCTUnwrap(findings.first { $0.kind == .longBreaks })
        XCTAssertEqual(breaks.count, 3)
        XCTAssertEqual(breaks.items.map(\.name), ["many breaks"])
        XCTAssertNil(findings.first { $0.kind == .longPrompts })
    }

    // MARK: - What it cost and how it went

    func testTheKindsOfTokenAddUpToTheCost() throws {
        try write([prompt("add a button"), reply("m1")], to: ".claude/projects/a/s1.jsonl")
        let report = report(index())
        let parts = report.total.parts
        XCTAssertEqual(parts.input, 1_000 * 4 / 1e6, accuracy: 1e-12)
        XCTAssertEqual(parts.output, 100 * 20 / 1e6, accuracy: 1e-12)
        XCTAssertEqual(parts.cacheRead, 10_000 * 0.2 / 1e6, accuracy: 1e-12)
        // An hour in the cache costs twice the input price, five minutes a quarter more
        XCTAssertEqual(parts.cacheWrite, (2_000 * 8 + 1_000 * 5) / 1e6, accuracy: 1e-12)
        XCTAssertEqual(parts.input + parts.output + parts.cacheRead + parts.cacheWrite, report.total.cost, accuracy: 1e-12)
        XCTAssertEqual(report.total.cacheShare, 10_000 / 14_000, accuracy: 1e-9)
        XCTAssertEqual(report.days.flatMap(\.models.values).reduce(0, +), report.total.cost, accuracy: 1e-12)
        XCTAssertEqual(report.flow.values.flatMap(\.values).reduce(0, +), report.total.cost, accuracy: 1e-12)
        XCTAssertEqual(report.modelKinds.values.flatMap(\.values).reduce(0, +), report.total.cost, accuracy: 1e-12)
    }

    func testSubagentsByType() throws {
        try write([prompt("go"), reply("m1")], to: ".claude/projects/a/s1.jsonl")
        try write([reply("m2", sidechain: true)], to: ".claude/projects/a/s1/subagents/agent-x.jsonl")
        try write([#"{"agentType":"Explore"}"#], to: ".claude/projects/a/s1/subagents/agent-x.meta.json")
        try write([reply("m3", sidechain: true)], to: ".claude/projects/a/s1/subagents/agent-y.jsonl")
        let report = report(index())
        XCTAssertEqual(Set(report.agents.map(\.name)), ["Explore", ""])
        XCTAssertEqual(report.sessions.count, 1)
        XCTAssertEqual(report.sessions[0].subagentCost, report.agents.reduce(0) { $0 + $1.amount.cost }, accuracy: 1e-12)
    }

    func testPromptsOfASessionWithTheirCostAndWords() throws {
        let file = try write([
            prompt("first one", ago: 100), reply("m1", ago: 90),
            prompt("second one", ago: 80), reply("m2", ago: 70), reply("m3", ago: 60), reply("m4", ago: 55, output: 90_000),
            prompt("third one", ago: 50), reply("m5", ago: 40)
        ], to: ".claude/projects/a/s1.jsonl")
        let session = try XCTUnwrap(report(index()).sessions.first)
        XCTAssertEqual(session.prompts.count, 3)
        XCTAssertEqual(session.prompts.reduce(0) { $0 + $1.cost }, session.amount.cost, accuracy: 1e-9)
        let texts = UsageLogReader.prompts(in: file.path, provider: .claude)
        XCTAssertEqual(session.prompts.map { texts[$0.time] }, ["first one", "second one", "third one"])
        guard case .onePrompt(let number, _, let share) = session.verdict else { return XCTFail("\(String(describing: session.verdict))") }
        XCTAssertEqual(number, 2)
        XCTAssertGreaterThan(share, 0.9)
    }

    func testGradeAndNotes() throws {
        XCTAssertNil(report(index()).grade)
        let edit = #""file_path":"/a/x.swift""#
        try write([prompt("add a button"), reply("m1", content: tool("Edit", "t1", edit))], to: ".claude/projects/a/s1.jsonl")
        var report = report(index())
        // All right first time, 71% from the cache, nothing redone
        XCTAssertEqual(report.grade, "A")
        XCTAssertTrue(report.notes(history: nil, now: now).isEmpty)

        report.simple = SimpleWork(cost: 50, cheaper: 20, models: ["claude-sonnet-5-6"])
        XCTAssertEqual(report.notes(history: nil, now: now), [.simpleWork(cost: 50, cheaper: 20, models: ["Sonnet 5.6"])])
        XCTAssertEqual(ModelPrices.cheaper(than: "claude-opus-5-5"), "claude-sonnet-5-6")
        XCTAssertNil(ModelPrices.cheaper(than: "claude-sonnet-5-6"))

        var history = InsightsReport()
        let today = Calendar.current.startOfDay(for: now)
        history.days = [0, 7, 14].map { back in
            UsageDay(date: Calendar.current.date(byAdding: .day, value: -back, to: today)!, provider: .claude, cost: back == 0 ? 30 : 10)
        }
        let weekday = Calendar.current.component(.weekday, from: now)
        XCTAssertEqual(report.notes(history: history, now: now).first, .busyToday(times: 3, weekday: weekday))
    }

    func testWhatBecameOfTheWork() throws {
        // Not in the temporary folder: files there are nobody's work
        let caches = try XCTUnwrap(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)
        let repo = caches.appendingPathComponent("tokenwatch-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: repo) }
        func git(_ arguments: String...) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["git", "-C", repo.path, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"] + arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0, arguments.joined(separator: " "))
        }
        func commit(_ name: String) throws {
            try name.write(to: repo.appendingPathComponent(name), atomically: true, encoding: .utf8)
            try git("add", name)
            try git("commit", "-m", name)
        }
        try git("init", "-b", "main")
        try commit("landed")
        try commit("taken-back")
        try git("revert", "--no-edit", "HEAD")
        try git("checkout", "-b", "try")
        try commit("elsewhere")
        try git("checkout", "main")

        func session(_ id: String, _ path: String?) throws {
            let content = path.map { tool("Edit", "t-" + id, #""file_path":"\#($0)""#) } ?? "[]"
            try write([prompt("go", session: id), reply("m-" + id, session: id, content: content)], to: ".claude/projects/a/\(id).jsonl")
        }
        for name in ["landed", "taken-back", "elsewhere", "lying-around"] { try session(name, repo.appendingPathComponent(name).path) }
        try session("outside", caches.appendingPathComponent("nowhere/x").path)
        try session("scratch", "/tmp/x")
        try session("talk", nil)

        let index = index()
        let outcomes = OutcomeFinder.outcomes(index: index, home: home)
        XCTAssertEqual(outcomes, [
            "landed": .main, "taken-back": .reverted, "elsewhere": .branch, "lying-around": .uncommitted,
            "outside": .noGit, "scratch": .noEdits, "talk": .noEdits
        ])
        let groups = report(index).outcomes(outcomes)
        XCTAssertEqual(groups.map(\.outcome), [.main, .branch, .uncommitted, .reverted, .noEdits, .noGit])
        XCTAssertEqual(groups.map(\.sessions), [1, 1, 1, 1, 2, 1])
    }

    // MARK: - Compressed files and the year

    private func codexLines(_ replies: Int) -> [String] {
        [#"{"timestamp":"\#(stamp(120))","type":"session_meta","payload":{"id":"c1","cwd":"/tmp/none/app"}}"#]
            + (1...replies).map {
                #"{"timestamp":"\#(stamp(60))","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#($0 * 100),"cached_input_tokens":0,"output_tokens":\#($0 * 10),"total_tokens":\#($0 * 110)},"last_token_usage":{"input_tokens":100,"cached_input_tokens":0,"output_tokens":10,"total_tokens":110}}}}"#
            }
    }

    private func compress(_ url: URL, to path: String) throws {
        let data = try Data(contentsOf: url)
        var packed = Data(count: ZSTD_compressBound(data.count))
        let size = packed.withUnsafeMutableBytes { to in
            data.withUnsafeBytes { ZSTD_compress(to.baseAddress, to.count, $0.baseAddress, $0.count, 3) }
        }
        let target = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try packed.prefix(size).write(to: target)
    }

    func testCodexFileCountsTheSameAfterItIsCompressedAndMoved() throws {
        // Longer than one read, so lines are split over several
        let plain = try write(codexLines(5_000), to: ".codex/sessions/2026/12/rollout-1.jsonl")
        var index = index()
        let before = report(index).total.tokens
        XCTAssertGreaterThan(before, 0)

        try compress(plain, to: ".codex/archived_sessions/rollout-1.jsonl.zst")
        try FileManager.default.removeItem(at: plain)
        XCTAssertTrue(index.update(home: home) { _ in })
        XCTAssertEqual(index.files.map(\.isCompressed), [true])
        XCTAssertEqual(report(index).total.tokens, before)
        XCTAssertFalse(index.update(home: home) { _ in }, "read once")
    }

    func testDamagedCompressedFileKeepsWhatCameBefore() throws {
        try write(["not zstd"], to: ".codex/sessions/rollout-2.jsonl.zst")
        try write([reply("m1")], to: ".claude/projects/a/s1.jsonl")
        XCTAssertEqual(report(index()).replies, 1)
    }

    func testActivityKeepsADayWhoseFilesAreGone() throws {
        try write([reply("m1", ago: 0), reply("m2", ago: 40 * 86_400)], to: ".claude/projects/a/s1.jsonl")
        var log = ActivityLog()
        log.merge(index(), now: now)
        let full = log
        log.merge(UsageLogIndex(), now: now)
        XCTAssertEqual(log, full)

        let year = log.year(now: now)
        XCTAssertEqual(year.count, ActivityLog.weeks)
        XCTAssertEqual(year.flatMap(\.days).filter { $0.total > 0 }.map(\.total), [14_100, 14_100])
        XCTAssertEqual(year.last?.days.last?.tokens, [.claude: 14_100])
        XCTAssertEqual(year.last?.height, 7)

        log.merge(UsageLogIndex(), now: now.addingTimeInterval(380 * 86_400))
        XCTAssertTrue(log.days.isEmpty)
    }

    func testOneHugeDayDoesNotPaleTheOthers() throws {
        // The biggest is 1000 times the next
        let lines = [1, 2, 3, 4, 5, 6, 7, 8000].enumerated().map { day, size in
            reply("m\(day)", ago: Double(day) * 86_400, output: size * 100_000)
        }
        try write(lines, to: ".claude/projects/a/s1.jsonl")
        var log = ActivityLog()
        log.merge(index(), now: now)
        let levels = log.year(now: now).flatMap(\.days).filter { $0.total > 0 }.map(\.level)
        XCTAssertEqual(levels, [4, 3, 3, 2, 2, 1, 1, 1])
    }
}
