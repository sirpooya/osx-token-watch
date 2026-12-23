import XCTest
@testable import TokenWatchCore

final class AgentSessionTests: XCTestCase {
    private var home = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: home) }

    private func write(_ text: String, to path: String) throws -> URL {
        let file = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }

    private func claude(_ pid: Int, _ status: String, name: String? = nil) throws {
        let name = name.map { #","name":"\#($0)""# } ?? ""
        _ = try write(#"{"pid":\#(pid),"sessionId":"s\#(pid)","cwd":"/code/shop","startedAt":1000000,"entrypoint":"claude-vscode","status":"\#(status)","statusUpdatedAt":2000000\#(name)}"#,
                      to: ".claude/sessions/\(pid).json")
    }

    func testClaudeStatesNamesAndOrder() throws {
        try claude(1, "idle")
        try claude(2, "busy", name: "Checkout")
        try claude(3, "waiting")
        _ = try write("not json", to: ".claude/sessions/4.json")
        let sessions = AgentSession.inOrder(ClaudeSessionFiles.read(home: home) { _ in Date(timeIntervalSince1970: 990) })
        XCTAssertEqual(sessions.map(\.state), [.waiting, .working, .idle])
        XCTAssertEqual(sessions.map(\.title), ["shop", "Checkout", "shop"])
        XCTAssertEqual(sessions[0].since, Date(timeIntervalSince1970: 2000))
        XCTAssertTrue(sessions[0].isInEditor)
    }

    func testClaudeSessionWhoseProgramIsGone() throws {
        try claude(1, "busy")
        XCTAssertTrue(ClaudeSessionFiles.read(home: home) { _ in nil }.isEmpty)
        // Its number was given to a program that started later
        XCTAssertTrue(ClaudeSessionFiles.read(home: home) { _ in Date(timeIntervalSince1970: 5000) }.isEmpty)
    }

    private func codexLog(_ id: String, source: String = #""vscode""#, turns: [String]) throws -> URL {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        let lines = [#"{"type":"session_meta","payload":{"id":"\#(id)","cwd":"/code/app","originator":"codex_vscode","source":\#(source),"text":"\#(String(repeating: "x", count: 90_000))"}}"#]
            + turns.map { #"{"timestamp":"2026-12-23T09:12:00.500Z","type":"event_msg","payload":{"type":"\#($0)"}}"# }
            + [#"{"type":"response_item","payload":{"text":"about \"task_started\""}}"#]
        return try write(lines.joined(separator: "\n") + "\n",
                         to: String(format: ".codex/sessions/%04d/%02d/%02d/rollout-\(id).jsonl", day.year!, day.month!, day.day!))
    }

    func testCodexStatesAndNames() throws {
        _ = try codexLog("a", turns: ["task_started", "task_complete", "task_started"])
        _ = try codexLog("b", turns: ["task_started", "turn_aborted"])
        _ = try codexLog("child", source: #"{"subagent":{}}"#, turns: ["task_started"])
        _ = try write(#"{"id":"a","thread_name":"Old"}"# + "\n" + #"{"id":"a","thread_name":"Login"}"# + "\n", to: ".codex/session_index.jsonl")
        var files = CodexSessionFiles()
        XCTAssertTrue(files.read(home: home, processes: []).isEmpty, "Codex is not running")
        let sessions = files.read(home: home, processes: [(7, "/code/app")]).sorted { $0.id < $1.id }
        XCTAssertEqual(sessions.map(\.id), ["a", "b"])
        XCTAssertEqual(sessions.map(\.state), [.working, .idle])
        XCTAssertEqual(sessions.map(\.title), ["Login", "app"])
        XCTAssertEqual(sessions[0].pid, 7)
        XCTAssertNotNil(sessions[0].since)
    }

    func testCodexSessionLeftBehind() throws {
        let log = try codexLog("a", turns: ["task_started"])
        var files = CodexSessionFiles()
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-1200)], ofItemAtPath: log.path)
        XCTAssertEqual(files.read(home: home, processes: [(7, "/")]).map(\.state), [.idle])
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-7200)], ofItemAtPath: log.path)
        XCTAssertTrue(files.read(home: home, processes: [(7, "/")]).isEmpty)
    }

    func testProcessLookupKnowsThisProgram() {
        let me = ProcessInfo.processInfo.processIdentifier
        XCTAssertNotNil(ProcessLookup.info(me))
        XCTAssertNotNil(ProcessLookup.folder(me))
        XCTAssertNil(ProcessLookup.info(-5))
    }
}
