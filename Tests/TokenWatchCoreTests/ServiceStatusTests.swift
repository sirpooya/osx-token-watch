import XCTest
@testable import TokenWatchCore

final class ServiceStatusTests: XCTestCase {
    private func claude(_ code: String, api: String = "operational", incidents: String = "[]") throws -> ServiceStatus? {
        try ServiceStatusPage.claude(Data("""
        {"components": [{"name": "claude.ai", "status": "major_outage"},
                        {"name": "Claude API (api.anthropic.com)", "status": "\(api)"},
                        {"name": "Claude Code", "status": "\(code)"}],
         "incidents": \(incidents)}
        """.utf8))
    }

    private func codex(_ affected: String, incidents: String = "[]") throws -> ServiceStatus? {
        try ServiceStatusPage.codex(Data("""
        {"summary": {"structure": {"items": [
            {"group": {"name": "APIs", "components": [{"component_id": "chat", "name": "Chat Completions"}]}},
            {"component": {"component_id": "lone", "name": "Something"}},
            {"group": {"name": "Codex", "components": [{"component_id": "web", "name": "Codex on Web"}, {"component_id": "cli", "name": "CLI"}]}}]},
         "affected_components": \(affected), "ongoing_incidents": \(incidents)}}
        """.utf8))
    }

    func testClaudeFine() throws {
        // claude.ai is down in this page, which says nothing about Claude Code
        XCTAssertNil(try claude("operational"))
    }

    func testClaudeSlowWithStart() throws {
        let status = try claude("degraded_performance", incidents: """
        [{"started_at": "2026-12-23T09:12:00.000Z", "components": [{"name": "Claude Code", "status": "x"}]},
         {"started_at": "2026-12-23T01:00:00Z", "components": [{"name": "claude.ai", "status": "x"}]}]
        """)
        XCTAssertEqual(status, ServiceStatus(level: .slow, service: "Claude Code", since: ISO8601DateFormatter().date(from: "2026-12-23T09:12:00Z")))
    }

    func testClaudeWorstPartIsNamed() throws {
        XCTAssertEqual(try claude("degraded_performance", api: "major_outage"), ServiceStatus(level: .down, service: "Claude API", since: nil))
        XCTAssertEqual(try claude("partial_outage", api: "major_outage")?.service, "Claude Code")
    }

    func testCodexOnlyCountsItsOwnParts() throws {
        XCTAssertNil(try codex("[]"))
        XCTAssertNil(try codex(#"[{"component_id": "chat", "status": "full_outage"}, {"component_id": "web", "status": "full_outage"}]"#))
        XCTAssertEqual(try codex(#"[{"component_id": "cli", "status": "degraded_performance"}]"#), ServiceStatus(level: .slow, service: "Codex", since: nil))
    }

    func testCodexDownWithStart() throws {
        let status = try codex(#"[{"component_id": "cli", "status": "full_outage"}]"#, incidents: """
        [{"published_at": "2026-12-23T09:12:00Z", "affected_components": [{"component_id": "cli", "status": "full_outage"}]}]
        """)
        XCTAssertEqual(status?.level, .down)
        XCTAssertNotNil(status?.since)
    }

    func testAnswerThatIsNotThePage() {
        XCTAssertThrowsError(try ServiceStatusPage.claude(Data("<html>".utf8)))
        XCTAssertThrowsError(try ServiceStatusPage.codex(Data("{}".utf8)))
    }
}
