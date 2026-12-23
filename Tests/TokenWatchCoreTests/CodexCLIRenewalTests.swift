import XCTest
@testable import TokenWatchCore

@MainActor
final class CodexCLIRenewalTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testAccountsAskingAtOnceShareOneRun() async {
        var runs = 0, isFresh = false
        let renewal = CodexCLIRenewal {
            runs += 1
            try? await Task.sleep(nanoseconds: 50_000_000)
            isFresh = true
        }
        async let first = renewal.renew { isFresh }
        async let second = renewal.renew { isFresh }
        let results = await [first, second]
        XCTAssertEqual(results, [true, true])
        XCTAssertEqual(runs, 1)
    }

    func testFailuresPauseLongerEachTimeUntilTheUserAsks() async {
        var runs = 0
        let renewal = CodexCLIRenewal { runs += 1 }
        func attempt(after seconds: TimeInterval) async {
            let renewed = await renewal.renew(now: now.addingTimeInterval(seconds)) { false }
            XCTAssertFalse(renewed)
        }
        await attempt(after: 0)
        await attempt(after: 30)
        XCTAssertEqual(runs, 1)
        await attempt(after: 60)
        await attempt(after: 150)
        XCTAssertEqual(runs, 2, "the second pause is two minutes")
        renewal.retryNow()
        await attempt(after: 151)
        XCTAssertEqual(runs, 3)
    }

    func testFindsCodexInsideTheNewestEditorExtension() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        for (version, age) in [("26.10", 0.0), ("26.9", 1000.0)] {
            let folder = home.appendingPathComponent(".vscode/extensions/openai.chatgpt-\(version)")
            let bin = folder.appendingPathComponent("bin/macos-aarch64")
            try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: bin.appendingPathComponent("codex").path, contents: Data(),
                                           attributes: [.posixPermissions: 0o755])
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-age)], ofItemAtPath: folder.path)
        }
        let found = CodexCLIRenewal.installedCopies(home: home, root: home)
        XCTAssertEqual(found.count, 2)
        XCTAssertTrue(found[0].path.contains("26.10"))
    }
}
