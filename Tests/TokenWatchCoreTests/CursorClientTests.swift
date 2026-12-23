import SQLite3
import XCTest
@testable import TokenWatchCore

/// Everything here is made up: no network, no Keychain and a temporary home folder
final class CursorClientTests: XCTestCase {
    private var home: URL!
    private var database: URL { home.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb") }

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("cursor test \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: database.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: home)
    }

    // MARK: - The answer

    func testNormalPlanUsesCursorsOwnPercentage() throws {
        let usage = try parse(#"""
            {"billingCycleStart":"2026-03-18T20:45:42.000Z","billingCycleEnd":"2026-04-18T20:45:42.000Z",
             "membershipType":"pro_plus","limitType":"user","isUnlimited":false,
             "individualUsage":{"plan":{"enabled":true,"used":86,"limit":2000,"remaining":1914,"totalPercentUsed":0.44},
                                "onDemand":{"enabled":false,"used":0,"limit":null,"remaining":null}},
             "teamUsage":{}}
            """#)
        XCTAssertEqual(usage.plan, "Pro Plus")
        XCTAssertEqual(usage.limits, [
            ToolLimit(kind: .cursorPlan, percentage: 0.44, resetsAt: ToolRequest.date("2026-04-18T20:45:42Z"), window: 31 * 86400)
        ])
    }

    func testCentsWhenThereIsNoPercentage() throws {
        let usage = try parse(#"{"membershipType":"hobby","individualUsage":{"plan":{"used":500,"limit":2000}}}"#)
        XCTAssertEqual(usage.limits, [ToolLimit(kind: .cursorPlan, percentage: 25, resetsAt: nil, window: nil)])
        XCTAssertEqual(usage.plan, "Hobby")
    }

    func testOnDemandWithItsOwnLimit() throws {
        let usage = try parse(#"""
            {"membershipType":"pro","individualUsage":{"plan":{"used":2400,"limit":2000},
             "onDemand":{"enabled":true,"used":500,"limit":10000}},"teamUsage":{"onDemand":{"used":9,"limit":10}}}
            """#)
        XCTAssertEqual(usage.limits.map(\.kind), [.cursorPlan, .cursorOnDemand])
        XCTAssertEqual(usage.limits.map(\.percentage), [100, 5])
    }

    func testOnDemandWithoutALimitIsLeftOut() throws {
        for onDemand in [#"{"enabled":true,"used":4471,"limit":null}"#, #"{"enabled":false,"used":0,"limit":5000}"#, #"{"used":3,"limit":0}"#] {
            let usage = try parse(#"{"membershipType":"pro","individualUsage":{"plan":{"used":1,"limit":2},"onDemand":\#(onDemand)}}"#)
            XCTAssertEqual(usage.limits.map(\.kind), [.cursorPlan], onDemand)
        }
    }

    func testTeamMember() throws {
        // Their own cap comes before what the team shares, and the team's on-demand limit counts when they have none
        let usage = try parse(#"""
            {"membershipType":"enterprise","limitType":"team","isUnlimited":false,
             "individualUsage":{"overall":{"enabled":true,"used":7500,"limit":10000}},
             "teamUsage":{"onDemand":{"enabled":true,"used":10,"limit":100},"pooled":{"enabled":true,"used":1,"limit":4}}}
            """#)
        XCTAssertEqual(usage.limits.map(\.percentage), [75, 10])

        let pooled = try parse(#"{"membershipType":"team","teamUsage":{"pooled":{"used":1,"limit":4}}}"#)
        XCTAssertEqual(pooled.limits.map(\.percentage), [25])
    }

    func testUnlimited() throws {
        let usage = try parse(#"""
            {"membershipType":"enterprise","isUnlimited":true,
             "individualUsage":{"plan":{"enabled":true,"used":0,"limit":0,"totalPercentUsed":0},"onDemand":{"enabled":true,"used":5,"limit":null}}}
            """#)
        XCTAssertEqual(usage, ToolUsage(limits: [], plan: "Enterprise", account: nil))

        // Some say unlimited and still count against a limit
        let counted = try parse(#"{"isUnlimited":true,"individualUsage":{"plan":{"used":1,"limit":2,"totalPercentUsed":50}}}"#)
        XCTAssertEqual(counted.limits.map(\.percentage), [50])
    }

    func testGarbage() {
        for text in ["", "<html>", "[]", "{}", #"{"error":"no"}"#, #"{"individualUsage":{"plan":7}}"#] {
            XCTAssertThrowsError(try parse(text), text) { XCTAssertEqual($0 as? ToolError, .unreadable) }
        }
    }

    // MARK: - The cookie

    func testCookie() {
        let token = makeToken(user: "google-oauth2|user_01ABC")
        XCTAssertEqual(CursorClient.cookie(for: token), "WorkosCursorSessionToken=user_01ABC%3A%3A\(token)")
        XCTAssertNotNil(CursorClient.cookie(for: makeToken(user: "user_1")))
    }

    func testNoCookieForABadToken() {
        XCTAssertNil(CursorClient.cookie(for: makeToken(expiresIn: 30)))
        XCTAssertNil(CursorClient.cookie(for: makeToken(user: "a; other=1")))
        XCTAssertNil(CursorClient.cookie(for: makeToken() + "\nX: 1"))
        XCTAssertNil(CursorClient.cookie(for: "not a token"))
        XCTAssertNil(CursorClient.cookie(for: "a.b.c"))
    }

    // MARK: - Which login

    func testNobodySignedIn() async {
        let client = makeClient()
        XCTAssertFalse(client.isFound)
        await assertFetch(client, throws: .notSignedIn)
    }

    func testAppLogin() async throws {
        let token = makeToken()
        try writeDatabase(token)
        let client = makeClient(cli: makeToken(user: "someone_else"))
        XCTAssertTrue(client.isFound)
        let usage = try await client.fetch()
        XCTAssertEqual(usage.account, "me@example.com")
        XCTAssertEqual(usage.limits.map(\.percentage), [50])
        XCTAssertEqual(sent.cookies, [CursorClient.cookie(for: token)])
    }

    func testAppLoginInUTF16() async throws {
        try writeDatabase(makeToken(), encoding: .utf16LittleEndian)
        let usage = try await makeClient().fetch()
        XCTAssertEqual(usage.plan, "Pro")
    }

    func testDatabaseOfARunningCursor() async throws {
        // Still open, and the token is only in the -wal file
        let open = try writeDatabase(makeToken(), wal: true, close: false)
        defer { sqlite3_close(open) }
        XCTAssertGreaterThan(try Data(contentsOf: URL(fileURLWithPath: database.path + "-wal")).count, 0)
        XCTAssertTrue(makeClient().isFound)
        _ = try await makeClient().fetch()
    }

    func testDatabaseOfACursorThatHasQuit() async throws {
        try writeDatabase(makeToken(), wal: true)
        // Apple's SQLite keeps these two after closing, Cursor's own does not
        for name in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: database.path + name) }
        _ = try await makeClient().fetch()
        let files = try FileManager.default.contentsOfDirectory(atPath: database.deletingLastPathComponent().path)
        XCTAssertEqual(files, ["state.vscdb"], "nothing may be left behind in Cursor's folder")
    }

    func testEncryptedAppLoginCountsAsNone() async throws {
        try writeDatabase("cursor-safe-storage:v1:djEwAAAA")
        XCTAssertFalse(makeClient().isFound)
        await assertFetch(makeClient(), throws: .notSignedIn)
        _ = try await makeClient(cli: makeToken()).fetch()
    }

    func testExpiredAppLoginFallsBackToTheCLI() async throws {
        try writeDatabase(makeToken(expiresIn: -60))
        await assertFetch(makeClient(), throws: .loginExpired)
        await assertFetch(makeClient(cli: makeToken(expiresIn: -60)), throws: .loginExpired)
        XCTAssertEqual(sent.cookies, [])

        let token = makeToken(user: "cli")
        _ = try await makeClient(cli: token).fetch()
        XCTAssertEqual(sent.cookies, [CursorClient.cookie(for: token)])
    }

    func testErrorsOfTheService() async throws {
        try writeDatabase(makeToken())
        await assertFetch(makeClient(error: .loginExpired), throws: .loginExpired)
        await assertFetch(makeClient(error: .rateLimited), throws: .rateLimited)
    }

    func testKeychainPartitions() {
        let list = #"<plist version="1.0"><dict><key>Partitions</key><array><string>apple-tool:</string></array></dict></plist>"#
        XCTAssertEqual(ForeignKeychainItem.partitions(fromHex: list.utf8.map { String(format: "%02x", $0) }.joined()), ["apple-tool:"])
        XCTAssertEqual(ForeignKeychainItem.partitions(fromHex: "zz"), [])
    }

    // MARK: - Helpers

    private final class Sent: @unchecked Sendable {
        private let lock = NSLock()
        private var all: Set<String> = []
        func add(_ cookie: String) { lock.withLock { _ = all.insert(cookie) } }
        var cookies: Set<String?> { lock.withLock { Set(all) } }
    }
    private let sent = Sent()

    private func makeClient(cli: String? = nil, error: ToolError? = nil) -> CursorClient {
        let sent = sent
        return CursorClient(home: home, cliIsFound: { cli != nil }, cliToken: { cli }, send: { request in
            if let error { throw error }
            sent.add(request.value(forHTTPHeaderField: "Cookie") ?? "")
            switch request.url?.absoluteString {
            case "https://cursor.com/api/usage-summary":
                return Data(#"{"membershipType":"pro","individualUsage":{"plan":{"used":1,"limit":2}}}"#.utf8)
            case "https://cursor.com/api/auth/me":
                return Data(#"{"email":"me@example.com","sub":"user_1"}"#.utf8)
            default:
                throw ToolError.http(404)
            }
        })
    }

    private func assertFetch(_ client: CursorClient, throws expected: ToolError, line: UInt = #line) async {
        do {
            _ = try await client.fetch()
            XCTFail("should have failed", line: line)
        } catch {
            XCTAssertEqual(error as? ToolError, expected, line: line)
        }
    }

    private func parse(_ text: String) throws -> ToolUsage {
        try CursorClient.parse(Data(text.utf8))
    }

    private func makeToken(user: String = "auth0|user_1", expiresIn seconds: TimeInterval = 3600) -> String {
        let payload = #"{"sub":"\#(user)","exp":\#(Int(Date().timeIntervalSince1970 + seconds))}"#
        let base64url = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "header.\(base64url).signature"
    }

    @discardableResult
    private func writeDatabase(_ token: String, encoding: String.Encoding = .utf8, wal: Bool = false, close: Bool = true) throws -> OpaquePointer? {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(database.path, &db), SQLITE_OK)
        let blob = try XCTUnwrap(token.data(using: encoding)).map { String(format: "%02x", $0) }.joined()
        let value = encoding == .utf8 ? "'\(token)'" : "x'\(blob)'"
        let sql = (wal ? "PRAGMA journal_mode=WAL;" : "")
            + "CREATE TABLE ItemTable (key TEXT UNIQUE ON CONFLICT REPLACE, value BLOB);"
            + "INSERT INTO ItemTable VALUES ('cursorAuth/accessToken', \(value));"
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
        if close { sqlite3_close(db) }
        return close ? nil : db
    }
}
