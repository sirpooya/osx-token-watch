import XCTest
@testable import TokenWatchCore

final class PanelUsageTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func call(_ id: UInt64, ago: Double, read: Int32 = 90_000, write5m: Int32 = 0, write1h: Int32 = 0) -> UsageCall {
        UsageCall(id: id, time: now.timeIntervalSince1970 - ago, branch: 0, model: 0, input: 10_000, output: 1_000,
                  cacheRead: read, cacheWrite5m: write5m, cacheWrite1h: write1h, isFast: false)
    }

    private func file(_ session: String, _ calls: [UsageCall], provider: ProviderType = .claude, created: Double = 0) -> UsageLogFile {
        var file = UsageLogFile(path: "/tmp/none/\(session)-\(created).jsonl", provider: provider)
        file.session = session
        file.folder = "/tmp/none/shop"
        file.title = "Checkout"
        file.created = created
        file.strings = [provider == .claude ? "claude-opus-5-6" : "gpt-6.2-sol"]
        file.calls = calls
        return file
    }

    private func caches(_ files: [UsageLogFile]) -> [SessionCache] {
        var index = UsageLogIndex()
        index.files = files
        return SessionCache.recent(index, now: now)
    }

    func testTheCacheLastsAsLongAsItWasWrittenFor() {
        // The last reply only read: the hour of the one before it still counts, from the last reply on
        let hour = caches([file("a", [call(1, ago: 1000, write1h: 5), call(2, ago: 600)])])[0]
        XCTAssertEqual(hour.expires, now.addingTimeInterval(3000))
        XCTAssertTrue(hour.isWarm(now: now))
        XCTAssertEqual(hour.tokens, 100_000)
        XCTAssertEqual(hour.share, 0.9, accuracy: 0.001)

        // Both kinds: the short part is gone first
        XCTAssertFalse(caches([file("a", [call(1, ago: 600, write5m: 5, write1h: 5)])])[0].isWarm(now: now))
        XCTAssertFalse(caches([file("a", [call(1, ago: 600)])])[0].isWarm(now: now))
    }

    func testCodexHasNoTimeAndOldOrCompactedSessionsAreLeftOut() {
        let codex = caches([file("c", [call(1, ago: 60)], provider: .codex)])[0]
        XCTAssertNil(codex.expires)
        XCTAssertFalse(codex.isWarm(now: now))

        XCTAssertTrue(caches([file("old", [call(1, ago: 6 * 3600, write1h: 5)])]).isEmpty)

        var agent = file("a", [call(1, ago: 60, write1h: 5)])
        agent.isSubagent = true
        XCTAssertTrue(caches([agent]).isEmpty)

        var compacted = file("a", [call(1, ago: 60, write1h: 5)])
        compacted.tools = [UsageToolEvent(id: 1, time: compacted.calls[0].time, kind: .compact, name: 0, part: 0)]
        XCTAssertTrue(caches([compacted]).isEmpty)
        // It went on after that, so there is something to say again
        compacted.calls.append(call(2, ago: 30, write1h: 5))
        XCTAssertEqual(caches([compacted]).count, 1)
    }

    func testOneRowPerSessionNewestFirst() {
        let rows = caches([
            file("a", [call(1, ago: 900, write1h: 5)]), file("a", [call(2, ago: 300, write1h: 5)], created: 1), file("b", [call(3, ago: 600, write1h: 5)])
        ])
        XCTAssertEqual(rows.map(\.id), ["a", "b"])
        XCTAssertEqual(rows[0].lastReply, now.addingTimeInterval(-300))
    }

    func testDaysAddUpAndACopiedReplyCountsOnce() {
        var index = UsageLogIndex()
        let day = 86_400.0
        index.files = [
            file("a", [call(1, ago: 40 * day), call(2, ago: day), call(3, ago: 0)]),
            // A resumed session starts with a copy
            file("b", [call(2, ago: day), call(4, ago: 0)], created: 1),
            file("c", [call(5, ago: 0)], provider: .codex)
        ]
        let usage = PanelUsage(index: index, now: now, calendar: calendar)
        XCTAssertEqual(usage.days.count, 30)
        let claude = PanelUsage.Model(provider: .claude, id: "claude-opus-5-6")
        XCTAssertEqual(usage.days[29].models[claude]?.tokens, 202_000)
        XCTAssertEqual(usage.days[28].models[claude]?.tokens, 101_000)
        XCTAssertEqual(PanelUsage.total(of: usage.days).values.reduce(0) { $0 + $1.tokens }, 404_000)
        // 10K in at $4, 1K out at $20 and 90K from the cache at $0.20 per million
        XCTAssertEqual(usage.days[28].cost(.claude), 0.078, accuracy: 0.0001)
        XCTAssertEqual(usage.days[28].cost(.codex), 0)
    }
}
