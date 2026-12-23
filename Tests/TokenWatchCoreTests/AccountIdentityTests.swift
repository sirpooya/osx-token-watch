import XCTest
@testable import TokenWatchCore

/// `Account.isSameLogin` decides whether signing in renews an entry or adds one. Getting it wrong
/// makes a second account replace the first, or lists one account twice.
final class AccountIdentityTests: XCTestCase {
    private func account(_ org: String, _ name: String, key: String = "k") -> Account {
        Account(sessionKey: key, organizationId: org, organizationName: name)
    }

    func testTwoPeopleInOneTeamAreDifferentLogins() {
        XCTAssertFalse(account("org", "a@x.com").isSameLogin(as: account("org", "b@x.com")))
    }

    func testSigningInAgainIsTheSameLogin() {
        XCTAssertTrue(account("org", "a@x.com", key: "old").isSameLogin(as: account("org", "A@x.com", key: "new")))
    }

    func testOnePersonInTwoOrganizationsIsTwoLogins() {
        XCTAssertFalse(account("org1", "a@x.com").isSameLogin(as: account("org2", "a@x.com")))
    }

    func testCookieAccountNamedAfterItsOrganizationIsReplacedByTheRealLogin() {
        XCTAssertTrue(account("org", "Acme").isSameLogin(as: account("org", "a@x.com")))
    }

    func testPersonalAndTeamCodexAccountsOnOneEmailAreTwoLogins() {
        func codex(_ workspace: String?) -> Account {
            Account(sessionKey: "k", organizationId: "a@x.com", organizationName: "a@x.com",
                    provider: .codex, workspaceId: workspace)
        }
        XCTAssertFalse(codex("personal").isSameLogin(as: codex("team")))
        XCTAssertTrue(codex("team").isSameLogin(as: codex("team")))
        // Stored before workspaces were kept
        XCTAssertTrue(codex(nil).isSameLogin(as: codex("team")))
    }

    func testWorkspaceSurvivesARoundTripAndIsOptional() throws {
        let account = Account(sessionKey: "k", organizationId: "o", organizationName: "n", workspaceId: "w")
        let data = try JSONEncoder().encode(account)
        XCTAssertEqual(try JSONDecoder().decode(Account.self, from: data).workspaceId, "w")

        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old["workspaceId"] = nil
        let decoded = try JSONDecoder().decode(Account.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(decoded.workspaceId)
    }

    func testCachedCodexUsageSurvivesARoundTrip() throws {
        let data = CodexUsageData(
            primary: nil,
            secondary: .init(percentage: 41, resetsAt: Date(timeIntervalSince1970: 1_800_000_000)),
            extraUsage: nil
        )
        let back = try JSONDecoder().decode(CodexUsageData.self, from: JSONEncoder().encode(data))
        XCTAssertNil(back.primary)
        XCTAssertEqual(back.secondary?.percentage, 41)
        XCTAssertEqual(back.secondary?.resetsAt, data.secondary?.resetsAt)
    }
}
