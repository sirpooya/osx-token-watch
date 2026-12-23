import XCTest
@testable import TokenWatchCore

final class UsageOutlookTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let window: TimeInterval = 5 * 3600

    private func outlook(used: Double, elapsed: Double) -> UsageOutlook? {
        .make(used: used, resetsAt: now.addingTimeInterval(window * (1 - elapsed)), window: window, now: now)
    }

    func testSaysHowMuchIsLeftAtReset() {
        XCTAssertEqual(outlook(used: 20, elapsed: 0.5), .left(60))
        // Never "0% left" while it does not run out
        XCTAssertEqual(outlook(used: 49.9, elapsed: 0.5), .left(1))
    }

    func testSaysWhenItRunsOut() {
        guard case .runsOut(let seconds)? = outlook(used: 80, elapsed: 0.5) else { return XCTFail("runs out") }
        XCTAssertEqual(seconds, window * 0.5 / 4, accuracy: 1)
        XCTAssertEqual(outlook(used: 100, elapsed: 0.5), .reached)
    }

    func testSaysNothingWithoutAPace() {
        XCTAssertNil(outlook(used: 0, elapsed: 0.5))
        XCTAssertNil(outlook(used: 30, elapsed: 0.1))
        XCTAssertNil(outlook(used: 30, elapsed: 1.2))
        XCTAssertNil(UsageOutlook.make(used: 30, resetsAt: nil, window: window, now: now))
        XCTAssertNil(UsageOutlook.make(used: 30, resetsAt: now.addingTimeInterval(60), window: nil, now: now))
    }
}
