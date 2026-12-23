import XCTest
@testable import TokenWatchCore

@MainActor
final class AgentActivityWatcherTests: XCTestCase {
    func testReportsAWriteToASessionLogButNothingElse() async throws {
        let home = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        let project = home.appendingPathComponent(".claude/projects/some-project")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        // Let the creation above pass before listening
        try await Task.sleep(nanoseconds: 500_000_000)

        var reports = 0
        let watcher = AgentActivityWatcher { reports += 1 }
        watcher.start(home: home, latency: 0.1)
        try Data("x".utf8).write(to: home.appendingPathComponent("other.txt"))
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertEqual(reports, 0)

        try Data("{}".utf8).write(to: project.appendingPathComponent("session.jsonl"))
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertGreaterThan(reports, 0)
    }
}
