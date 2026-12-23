import XCTest
@testable import TokenWatchCore

/// Every login, name and figure here is made up
final class CopilotClientTests: XCTestCase {
    private var home: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("copilot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: home)
    }

    private func write(_ path: String, _ text: String) throws {
        let file = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    /// Answers only the working login and expects every request to go to GitHub
    private func client(working: String = "", environment: [String: String] = [:]) -> CopilotClient {
        CopilotClient(home: home, environment: environment) { request in
            guard request.url?.absoluteString == "https://api.github.com/copilot_internal/user",
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer \(working)" else {
                throw ToolError.loginExpired
            }
            return Data(#"{"copilot_plan": "business", "login": "mona"}"#.utf8)
        }
    }

    private func usage(_ json: String) throws -> ToolUsage {
        try CopilotClient.usage(from: Data(json.utf8))
    }

    private func assertFetch(_ client: CopilotClient, throws expected: ToolError, line: UInt = #line) async {
        do {
            _ = try await client.fetch()
            XCTFail("expected an error", line: line)
        } catch {
            XCTAssertEqual(error as? ToolError, expected, line: line)
        }
    }

    // MARK: - Answer

    func testPro() throws {
        let usage = try usage("""
        {"access_type_sku": "monthly_subscriber_quota", "copilot_plan": "individual", "login": "mona",
         "quota_reset_date": "2026-03-01", "quota_reset_date_utc": "2026-03-01T00:00:00.000Z",
         "quota_snapshots": {
           "chat": {"entitlement": 0, "percent_remaining": 100.0, "remaining": 0, "unlimited": true},
           "completions": {"entitlement": 0, "percent_remaining": 100.0, "remaining": 0, "unlimited": true},
           "premium_interactions": {"entitlement": 300, "percent_remaining": 31.5, "remaining": 94, "unlimited": false}}}
        """)
        XCTAssertEqual(usage.plan, "Pro")
        XCTAssertEqual(usage.account, "mona")
        XCTAssertEqual(usage.limits, [
            ToolLimit(kind: .copilotPremium, percentage: 68.5, resetsAt: ToolRequest.date("2026-03-01T00:00:00Z"),
                      window: 28 * 86400)
        ])
    }

    /// Premium requests are listed with an entitlement of 0, they are not part of the plan
    func testFree() throws {
        let usage = try usage("""
        {"access_type_sku": "free_limited_copilot", "copilot_plan": "individual", "quota_reset_date": "2026-08-01",
         "quota_snapshots": {
           "chat": {"entitlement": 200, "percent_remaining": 75.0, "remaining": 150, "unlimited": false},
           "premium_interactions": {"entitlement": 0, "percent_remaining": 0.0, "remaining": 0, "unlimited": false}}}
        """)
        XCTAssertEqual(usage.plan, "Free")
        XCTAssertNil(usage.account)
        XCTAssertEqual(usage.limits, [
            ToolLimit(kind: .copilotChat, percentage: 25, resetsAt: ToolRequest.date("2026-08-01T00:00:00Z"),
                      window: 31 * 86400)
        ])
    }

    func testOlderFreeAnswer() throws {
        let usage = try usage("""
        {"access_type_sku": "free_limited_copilot", "copilot_plan": "individual", "limited_user_reset_date": "2026-05-01",
         "monthly_quotas": {"chat": 500, "completions": 4000}, "limited_user_quotas": {"chat": 125, "completions": 4000}}
        """)
        XCTAssertEqual(usage.limits.map(\.kind), [.copilotChat])
        XCTAssertEqual(usage.limits.first?.percentage, 75)
        XCTAssertEqual(usage.limits.first?.window, 30 * 86400)
    }

    func testUnlimited() throws {
        let usage = try usage("""
        {"copilot_plan": "enterprise", "quota_snapshots": {
           "chat": {"entitlement": 0, "percent_remaining": 100.0, "unlimited": true},
           "premium_interactions": {"entitlement": 1000, "percent_remaining": 100.0, "unlimited": true}}}
        """)
        XCTAssertEqual(usage, ToolUsage(limits: [], plan: "Enterprise", account: nil))
    }

    func testMissingSnapshots() throws {
        XCTAssertEqual(try usage(#"{"copilot_plan": "business"}"#), ToolUsage(limits: [], plan: "Business", account: nil))
        XCTAssertEqual(try usage(#"{"copilot_plan": "business", "quota_snapshots": null}"#).limits, [])
        XCTAssertEqual(try usage(#"{"copilot_plan": "business", "quota_snapshots": {"chat": {}}}"#).limits, [])
    }

    func testNumbersAsTextAndOverTheLimit() throws {
        let usage = try usage("""
        {"quota_snapshots": {"premium_interactions": {"entitlement": "300", "remaining": "75"},
                             "chat": {"entitlement": 50, "percent_remaining": -20}}}
        """)
        XCTAssertEqual(usage.limits.map(\.percentage), [75, 100])
        XCTAssertNil(usage.limits.first?.resetsAt)
        XCTAssertNil(usage.limits.first?.window)
    }

    func testPlanNames() throws {
        for (id, name) in ["individual_pro": "Pro+", "individual_max": "Max", "individual_edu": "Student", "some_new_plan": "Some New Plan"] {
            XCTAssertEqual(try usage(#"{"copilot_plan": "\#(id)"}"#).plan, name)
        }
        XCTAssertNil(try usage(#"{"copilot_plan": "individual", "access_type_sku": "subscription_ended"}"#).plan)
    }

    func testGarbage() {
        for text in ["", "<html>", "[]", "{}", #"{"message": "Not Found"}"#] {
            XCTAssertThrowsError(try usage(text)) { XCTAssertEqual($0 as? ToolError, .unreadable) }
        }
    }

    // MARK: - Login

    func testNoLogin() async {
        XCTAssertFalse(client().isFound)
        await assertFetch(client(), throws: .notSignedIn)
    }

    func testAppsFile() async throws {
        try write(".config/github-copilot/apps.json", #"{"github.com:Iv1.made-up": {"user": "mona", "oauth_token": "made-up-a"}}"#)
        XCTAssertTrue(client().isFound)
        let usage = try await client(working: "made-up-a").fetch()
        XCTAssertEqual(usage.account, "mona")
    }

    func testHostsFileInXDGFolder() async throws {
        try write("elsewhere/github-copilot/hosts.json", #"{"github.com": {"user": "mona", "oauth_token": "made-up-h"}}"#)
        XCTAssertFalse(client().isFound)
        let environment = ["XDG_CONFIG_HOME": home.appendingPathComponent("elsewhere").path]
        let usage = try await client(working: "made-up-h", environment: environment).fetch()
        XCTAssertEqual(usage.plan, "Business")
    }

    func testDeadLoginGivesWayToTheNextOne() async throws {
        try write(".config/github-copilot/apps.json", #"{"github.com:Iv1.made-up": {"oauth_token": "made-up-a"}}"#)
        try write(".config/github-copilot/hosts.json", #"{"github.com": {"oauth_token": "made-up-h"}}"#)
        let usage = try await client(working: "made-up-h").fetch()
        XCTAssertEqual(usage.plan, "Business")
        await assertFetch(client(working: "another"), throws: .loginExpired)
    }

    func testEnterpriseOnly() async throws {
        try write(".config/github-copilot/hosts.json", #"{"github.example.com": {"oauth_token": "made-up"}, "github.com.example.com": {"oauth_token": "made-up"}}"#)
        try write(".config/github-copilot/apps.json", #"{"example.ghe.com:Iv1.made-up": {"oauth_token": "made-up"}}"#)
        try write(".copilot/config.json", #"{"lastLoggedInUser": {"host": "https://example.ghe.com", "login": "mona"}, "copilotTokens": {"https://example.ghe.com:mona": "made-up"}}"#)
        XCTAssertFalse(client().isFound)
        await assertFetch(client(), throws: .notSignedIn)
    }

    func testUnusableFiles() throws {
        try write(".config/github-copilot/apps.json", "not json")
        try write(".config/github-copilot/hosts.json", #"{"github.com": {"user": "mona", "oauth_token": ""}}"#)
        XCTAssertFalse(client().isFound)
    }

    func testCopilotCLI() async throws {
        let user = #""lastLoggedInUser": {"host": "https://github.com", "login": "mona"}"#
        // Its login is in the Keychain then, which we never ask for
        try write(".copilot/config.json", "// Managed by the CLI\n{\(user)}")
        XCTAssertFalse(client().isFound)

        try write(".copilot/config.json", "// Managed by the CLI\n{\(user), \"copilotTokens\": {\"https://github.com:mona\": \"made-up-old\"}}")
        _ = try await client(working: "made-up-old").fetch()

        try write(".copilot/config.json", "{\(user), \"authTokens\": {\"https://github.com:mona\": {\"token\": \"made-up-new\"}}}")
        _ = try await client(working: "made-up-new").fetch()
    }
}
