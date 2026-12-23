import XCTest
@testable import TokenWatchShared

final class WidgetSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func snapshot(resetIn minutes: Double?, remaining: Bool = false) -> WidgetSnapshot {
        var snapshot = WidgetSnapshot.sample
        snapshot.showsRemaining = remaining
        snapshot.limits = [.init(id: "a/five_hour", provider: "claude", title: "5-Hour Limit", name: "Claude", used: 42, color: nil, isWeekly: false,
                                 resetsAt: minutes.map { now.addingTimeInterval($0 * 60) })]
        return snapshot
    }

    private func left(_ minutes: Double) -> String? {
        let snapshot = snapshot(resetIn: minutes)
        return snapshot.timeLeft(of: snapshot.limits[0], at: now)
    }

    func testTimeLeftLikeInThePanel() {
        XCTAssertEqual(left(45), "45m left")
        XCTAssertEqual(left(71), "1h 11m left")
        XCTAssertEqual(left(185), "3h left")
        XCTAssertEqual(left(60 * 50), "2d left")
        XCTAssertNil(left(-1))
        XCTAssertNil(snapshot(resetIn: nil).timeLeft(of: snapshot(resetIn: nil).limits[0], at: now))
    }

    func testEmptyAgainAfterTheReset() {
        let used = snapshot(resetIn: 10)
        XCTAssertEqual(used.percentage(of: used.limits[0], at: now), 42)
        XCTAssertEqual(used.percentage(of: used.limits[0], at: now.addingTimeInterval(700)), 0)
        let remaining = snapshot(resetIn: 10, remaining: true)
        XCTAssertEqual(remaining.percentage(of: remaining.limits[0], at: now), 58)
        XCTAssertEqual(remaining.percentage(of: remaining.limits[0], at: now.addingTimeInterval(700)), 100)
        let endless = snapshot(resetIn: nil)
        XCTAssertEqual(endless.percentage(of: endless.limits[0], at: .distantFuture), 42)
    }

    func testFileRoundTrip() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertNil(WidgetSnapshot.load(from: file))
        try snapshot(resetIn: 10).save(to: file)
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.limits, snapshot(resetIn: 10).limits)
    }

    // MARK: - Pace

    private func limit(used: Double, hoursLeft: Double, course: [WidgetSnapshot.Point] = [], window: TimeInterval? = 5 * 3600) -> WidgetSnapshot.Limit {
        .init(id: "a/five_hour", provider: "claude", title: "", name: "", used: used, color: nil, isWeekly: false,
              resetsAt: now.addingTimeInterval(hoursLeft * 3600), window: window, course: course)
    }

    func testPaceIsTheDistanceToAnEvenOne() throws {
        let snapshot = WidgetSnapshot.sample
        // 3 of 5 hours gone
        let over = try XCTUnwrap(snapshot.pace(of: limit(used: 82, hoursLeft: 2), at: now))
        XCTAssertEqual(over.difference, 22)
        XCTAssertEqual(snapshot.paceText(over), "22% over pace")
        XCTAssertEqual(over.course, [.zero, CGPoint(x: 0.6, y: 0.82)])
        XCTAssertEqual(snapshot.paceText(try XCTUnwrap(snapshot.pace(of: limit(used: 42, hoursLeft: 2), at: now))), "18% under pace")
        XCTAssertEqual(snapshot.paceText(try XCTUnwrap(snapshot.pace(of: limit(used: 60, hoursLeft: 2), at: now))), "On pace")
    }

    func testNoPaceWithoutAWindow() {
        let snapshot = WidgetSnapshot.sample
        XCTAssertNil(snapshot.pace(of: limit(used: 42, hoursLeft: 2, window: nil), at: now))
        XCTAssertNil(snapshot.pace(of: limit(used: 42, hoursLeft: -1), at: now))
        // A reset further away than the window is long cannot be right
        XCTAssertNil(snapshot.pace(of: limit(used: 42, hoursLeft: 6), at: now))
    }

    func testCourseOnlyFromThisWindow() throws {
        let points = [-3.5, -1.5].map { WidgetSnapshot.Point(time: now.addingTimeInterval($0 * 3600), used: 30) }
        let pace = try XCTUnwrap(WidgetSnapshot.sample.pace(of: limit(used: 42, hoursLeft: 2, course: points), at: now))
        XCTAssertEqual(pace.course.count, 3)
        XCTAssertEqual(pace.course[1].x, 0.3, accuracy: 0.001)
    }

    // MARK: - Days

    func testDaysMoveOnWhenTheAppDidNotWrite() throws {
        var snapshot = WidgetSnapshot.sample
        let today = Calendar.current.startOfDay(for: now)
        snapshot.usage?.day = today
        snapshot.usage?.days = (1...30).map { .init(claude: .init(cost: Double($0), tokens: $0), codex: .init(cost: 100, tokens: 1)) }
        XCTAssertEqual(snapshot.spend(days: 1, provider: nil, at: today), .init(cost: 130, tokens: 31))
        XCTAssertEqual(snapshot.spend(days: 7, provider: "claude", at: today).cost, 189)
        let later = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 2, to: today))
        XCTAssertEqual(snapshot.spend(days: 1, provider: nil, at: later), .init())
        XCTAssertEqual(snapshot.spend(days: 3, provider: "claude", at: later).cost, 30)
        XCTAssertEqual(snapshot.days(30, at: later).count, 30)
        XCTAssertEqual(snapshot.spend(days: 30, provider: nil, at: later.addingTimeInterval(86400 * 90)).cost, 0)
    }
}
