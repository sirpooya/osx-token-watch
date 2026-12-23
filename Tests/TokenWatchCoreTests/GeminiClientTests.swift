import XCTest
@testable import TokenWatchCore

/// Everything here is made up, in a home folder of its own and without the network
final class GeminiClientTests: XCTestCase {
    private var home: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: home) }

    // MARK: - Gemini CLI

    func testGeminiCLI() async throws {
        try writeGeminiLogin()
        try write(".gemini/settings.json", #"{ /* mine */ "security": { "auth": { "selectedType": "oauth-personal" } } }"#)
        let service = Service([
            "loadCodeAssist": #"{"cloudaicompanionProject":"p-1","currentTier":{"id":"standard-tier","name":"Standard"},"paidTier":{"name":"Google AI Pro"}}"#,
            "retrieveUserQuota": Self.geminiQuota
        ])
        let client = client(service)
        XCTAssertTrue(client.isFound)
        let usage = try await client.fetch()

        XCTAssertEqual(usage.plan, "Google AI Pro")
        XCTAssertEqual(usage.account, "someone@example.com")
        XCTAssertEqual(usage.limits.map(\.kind), [.geminiPro, .geminiFlash])
        XCTAssertEqual(service.requests.map { $0.value(forHTTPHeaderField: "Authorization") }, ["Bearer made-up", "Bearer made-up"])
        XCTAssertEqual(service.body(1), #"{"project":"p-1"}"#)
    }

    func testFullestBucketOfEachFamily() throws {
        let limits = try GeminiClient.geminiLimits(Data(Self.geminiQuota.utf8))
        XCTAssertEqual(limits.map(\.kind), [.geminiPro, .geminiFlash])
        XCTAssertEqual(limits[0].percentage, 75, accuracy: 0.001)
        XCTAssertEqual(limits[0].resetsAt, ToolRequest.date("2026-12-24T10:00:00Z"))
        XCTAssertEqual(limits[0].window, 86400)
        XCTAssertEqual(limits[1].percentage, 100)
    }

    func testAccountAndPlanFallBack() async throws {
        try writeGeminiLogin(idToken: nil)
        try write(".gemini/google_accounts.json", #"{"active":"other@example.com","old":[]}"#)
        let service = Service(["loadCodeAssist": #"{"currentTier":{"name":"Standard"}}"#, "retrieveUserQuota": Self.geminiQuota])
        let usage = try await client(service).fetch()
        XCTAssertEqual(usage.account, "other@example.com")
        XCTAssertEqual(usage.plan, "Standard")
        XCTAssertEqual(service.body(1), "{}")
    }

    func testNoBucketsIsUnreadable() {
        for answer in ["{}", #"{"buckets":[]}"#, #"{"buckets":[{"modelId":"gemini-pro"}]}"#, "<html>"] {
            XCTAssertThrowsError(try GeminiClient.geminiLimits(Data(answer.utf8))) { XCTAssertEqual($0 as? ToolError, .unreadable) }
        }
        for answer in ["{}", #"{"groups":[{"displayName":"Gemini Models"}]}"#] {
            XCTAssertThrowsError(try GeminiClient.antigravityLimits(Data(answer.utf8))) { XCTAssertEqual($0 as? ToolError, .unreadable) }
        }
    }

    func testOtherSetupsAreNoLogin() async throws {
        try writeGeminiLogin()
        for type in ["gemini-api-key", "vertex-ai"] {
            try write(".gemini/settings.json", #"{"security":{"auth":{"selectedType":"\#(type)"}}}"#)
            let client = client(Service())
            XCTAssertFalse(client.isFound)
            await expect(.notSignedIn, from: client)
        }
    }

    func testNothingInstalled() async {
        XCTAssertFalse(client(Service()).isFound)
        await expect(.notSignedIn, from: client(Service()))
    }

    // MARK: - Renewing

    func testExpiredTokenWithoutTheCLI() async throws {
        try writeGeminiLogin(expiresIn: -60)
        let service = Service()
        await expect(.loginExpired, from: client(service))
        XCTAssertTrue(service.requests.isEmpty)
    }

    func testExpiredTokenIsRenewedInMemoryOnce() async throws {
        try writeGeminiLogin(expiresIn: -60)
        try installCLI()
        let file = home.appendingPathComponent(".gemini/oauth_creds.json")
        let before = try Data(contentsOf: file)
        let service = Service(["token": #"{"access_token":"renewed","expires_in":3599}"#,
                               "loadCodeAssist": "{}", "retrieveUserQuota": Self.geminiQuota])
        _ = try await client(service).fetch()
        _ = try await client(service).fetch()

        XCTAssertEqual(service.requests.map(\.name),
                       ["token", "loadCodeAssist", "retrieveUserQuota", "loadCodeAssist", "retrieveUserQuota"])
        let sent = Set((service.body(0) ?? "").split(separator: "&").map(String.init))
        XCTAssertTrue(sent.isSuperset(of: ["client_id=made%2Dup%2Eid", "client_secret=made%2Dup%2Dsecret", "grant_type=refresh%5Ftoken"]))
        XCTAssertEqual(service.requests[1].value(forHTTPHeaderField: "Authorization"), "Bearer renewed")
        XCTAssertEqual(try Data(contentsOf: file), before, "the CLI's file is never written")
    }

    func testWithdrawnLogin() async throws {
        try writeGeminiLogin(expiresIn: -60)
        try installCLI()
        await expect(.loginExpired, from: client(Service(errors: ["token": .http(400)])))
    }

    // MARK: - Antigravity CLI

    func testAntigravity() async throws {
        try write(Self.antigravityFile, """
        {"auth_method":"consumer","id_token_email":"someone@example.com",
         "token":{"access_token":"made-up-too","expiry":"2099-01-01T00:00:00.123456789Z"}}
        """)
        let service = Service([
            "loadCodeAssist": #"{"cloudaicompanionProject":"p-2","currentTier":{"name":"Antigravity"}}"#,
            "retrieveUserQuotaSummary": Self.antigravityQuota
        ])
        let client = client(service)
        XCTAssertTrue(client.isFound)
        let usage = try await client.fetch()
        XCTAssertEqual(usage.account, "someone@example.com")
        XCTAssertNil(usage.plan)
        XCTAssertEqual(usage.limits.map(\.kind), [.geminiFiveHour, .geminiWeekly])
        XCTAssertEqual(service.requests[1].value(forHTTPHeaderField: "Authorization"), "Bearer made-up-too")
        XCTAssertEqual(service.requests[1].value(forHTTPHeaderField: "X-Aicode-Account-Track"), "consumer")
        XCTAssertEqual(service.body(1), #"{"project":"p-2"}"#)
    }

    func testFullestBucketOfEachWindow() throws {
        let limits = try GeminiClient.antigravityLimits(Data(Self.antigravityQuota.utf8))
        XCTAssertEqual(limits.map(\.kind), [.geminiFiveHour, .geminiWeekly])
        XCTAssertEqual(limits[0].percentage, 10, accuracy: 0.001, "the disabled bucket is fuller and does not count")
        XCTAssertNil(limits[0].resetsAt, "1970 means there is no reset")
        XCTAssertEqual(limits[0].window, 5 * 3600)
        XCTAssertEqual(limits[1].percentage, 60, accuracy: 0.001)
        XCTAssertEqual(limits[1].resetsAt, ToolRequest.date("2026-12-28T00:00:00Z"))
        XCTAssertEqual(limits[1].window, 7 * 86400)
    }

    func testExpiredAntigravityToken() async throws {
        for expiry in ["2020-01-01T00:00:00Z", "2020-01-01T00:00:00.123456789+03:30"] {
            try write(Self.antigravityFile, #"{"token":{"access_token":"old","expiry":"\#(expiry)"}}"#)
            let service = Service()
            await expect(.loginExpired, from: client(service))
            XCTAssertTrue(service.requests.isEmpty)
        }
    }

    func testAntigravityStepsInForADeadGeminiLogin() async throws {
        try writeGeminiLogin()
        try write(Self.antigravityFile, #"{"access_token":"made-up-too"}"#)
        let service = Service(["loadCodeAssist": #"{"cloudaicompanionProject":"p"}"#, "retrieveUserQuotaSummary": Self.antigravityQuota],
                              errors: ["retrieveUserQuota": .loginExpired])
        let usage = try await client(service).fetch()
        XCTAssertEqual(usage.limits.map(\.kind), [.geminiFiveHour, .geminiWeekly])
    }

    func testAntigravityInTheKeychain() async throws {
        let quota = ["loadCodeAssist": #"{"cloudaicompanionProject":"p"}"#, "retrieveUserQuotaSummary": Self.antigravityQuota]
        func login(_ token: String) -> String { #"{"token":{"access_token":"\#(token)"}}"# }
        let items = ["antigravity": login("old"),
                     "antigravity-unified": "go-keyring-base64:" + Data(login("new").utf8).base64EncodedString()]

        func token(_ items: [String: String]) async throws -> String? {
            let service = Service(quota)
            let client = client(service, items: items)
            XCTAssertTrue(client.isFound)
            _ = try await client.fetch()
            return service.requests[0].value(forHTTPHeaderField: "Authorization")
        }
        var used = try await token(items)
        XCTAssertEqual(used, "Bearer old")
        used = try await token(items.filter { $0.key == "antigravity-unified" })
        XCTAssertEqual(used, "Bearer new")
        try write(".gemini/antigravity-unified-session", "")
        used = try await token(items)
        XCTAssertEqual(used, "Bearer new")

        try write(Self.antigravityFile, login("file"))
        used = try await token(items)
        XCTAssertEqual(used, "Bearer file")
        try write(Self.antigravityFile, #"{"token":{"access_token":"file","expiry":"2020-01-01T00:00:00Z"}}"#)
        used = try await token(items)
        XCTAssertEqual(used, "Bearer new")
    }

    func testUnreadableKeychainItem() async {
        await expect(.loginExpired, from: client(Service(), items: ["antigravity": "go-keyring-base64:e30="]))
    }

    func testBeingRateLimitedIsPassedOn() async throws {
        try writeGeminiLogin()
        try write(Self.antigravityFile, #"{"access_token":"made-up-too"}"#)
        await expect(.rateLimited, from: client(Service(errors: ["loadCodeAssist": .rateLimited])))
    }

    // MARK: - Made-up data

    private static let antigravityFile = ".gemini/antigravity-cli/antigravity-oauth-token"

    private static let geminiQuota = """
    {"buckets":[
      {"modelId":"gemini-3-pro-preview","remainingFraction":0.9,"resetTime":"2026-12-24T08:00:00Z","tokenType":"REQUESTS"},
      {"modelId":"gemini-3-pro-preview","remainingFraction":0.25,"resetTime":"2026-12-24T10:00:00Z","tokenType":"INPUT"},
      {"modelId":"gemini-2.5-pro","remainingFraction":0.5},
      {"modelId":"gemini-2.5-flash","remainingFraction":1},
      {"modelId":"gemini-2.5-flash-lite","remainingFraction":0},
      {"modelId":"gemini-2.5-flash-image"},
      {"modelId":"something-else","remainingFraction":0}
    ]}
    """

    private static let antigravityQuota = """
    {"groups":[
      {"displayName":"Gemini Models","buckets":[
        {"bucketId":"gemini-weekly","window":"weekly","remainingFraction":0.8,"resetTime":"2026-12-29T00:00:00Z"},
        {"bucketId":"gemini-5h","window":"5h","remainingFraction":0.9,"resetTime":"1970-01-01T00:00:00Z"}]},
      {"displayName":"Claude and GPT models","buckets":[
        {"bucketId":"3p-weekly","window":"weekly","remainingFraction":0.4,"resetTime":"2026-12-28T00:00:00Z"},
        {"bucketId":"3p-5h","window":"5h","remainingFraction":0.1,"disabled":true}]}
    ]}
    """

    private func client(_ service: Service, items: [String: String] = [:]) -> GeminiClient {
        GeminiClient(home: home, root: home, itemIsReadable: { items[$0] != nil }, itemSecret: { items[$0] },
                     send: { try service.answer($0) })
    }

    private func expect(_ error: ToolError, from client: GeminiClient, line: UInt = #line) async {
        do {
            _ = try await client.fetch()
            XCTFail("expected \(error)", line: line)
        } catch let thrown {
            XCTAssertEqual(thrown as? ToolError, error, line: line)
        }
    }

    private func write(_ path: String, _ text: String) throws {
        let file = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func writeGeminiLogin(expiresIn: TimeInterval = 3600, idToken: String? = GeminiClientTests.idToken) throws {
        var login: [String: Any] = ["access_token": "made-up", "refresh_token": UUID().uuidString,
                                    "expiry_date": (Date().timeIntervalSince1970 + expiresIn) * 1000]
        login["id_token"] = idToken
        try write(".gemini/oauth_creds.json", String(decoding: JSONSerialization.data(withJSONObject: login), as: UTF8.self))
    }

    private static let idToken = "e30." + Data(#"{"email":"someone@example.com"}"#.utf8).base64EncodedString()
        .replacingOccurrences(of: "=", with: "") + ".x"

    /// Laid out like npm does it: the command is a link into the package
    private func installCLI() throws {
        let package = "opt/homebrew/lib/node_modules/@google/gemini-cli/bundle"
        try write("\(package)/gemini.js", "import './chunk-A.js';")
        try write("\(package)/chunk-A.js", """
        var OAUTH_CLIENT_ID = "made-up.id";
        var OAUTH_CLIENT_SECRET = "made-up-secret";
        """)
        let bin = home.appendingPathComponent("opt/homebrew/bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: bin.appendingPathComponent("gemini").path,
                                                   withDestinationPath: "../lib/node_modules/@google/gemini-cli/bundle/gemini.js")
    }
}

/// Answers by the last word of the address and remembers what it was asked
private final class Service: @unchecked Sendable {
    private let answers: [String: String]
    private let errors: [String: ToolError]
    private(set) var requests: [URLRequest] = []

    init(_ answers: [String: String] = [:], errors: [String: ToolError] = [:]) {
        self.answers = answers
        self.errors = errors
    }

    func answer(_ request: URLRequest) throws -> Data {
        requests.append(request)
        if let error = errors[request.name] { throw error }
        return Data((answers[request.name] ?? "{}").utf8)
    }

    func body(_ index: Int) -> String? { requests[index].httpBody.map { String(decoding: $0, as: UTF8.self) } }
}

private extension URLRequest {
    var name: String { url?.lastPathComponent.components(separatedBy: ":").last ?? "" }
}
