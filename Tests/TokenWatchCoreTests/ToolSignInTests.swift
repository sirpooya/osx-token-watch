import CryptoKit
import XCTest
@testable import TokenWatchCore

/// Made-up answers, no network and no browser
final class ToolSignInTests: XCTestCase {
    /// Answers in order and remembers what was asked
    private final class Service: @unchecked Sendable {
        var answers: [Result<String, Error>]
        var requests: [URLRequest] = []
        init(_ answers: [Result<String, Error>]) { self.answers = answers }

        func send(_ request: URLRequest) throws -> Data {
            requests.append(request)
            return Data(try answers.removeFirst().get().utf8)
        }
    }

    private final class Clock: @unchecked Sendable { var waits: [TimeInterval] = [] }

    private let device = #"{"device_code":"dev/1","user_code":"AB12-CD34","verification_uri":"https://github.com/login/device","expires_in":900,"interval":5}"#

    func testCursorWaitsForThePage() async throws {
        let service = Service([.failure(ToolError.http(404)), .failure(URLError(.networkConnectionLost)), .success(#"{"accessToken":"a.b.c","refreshToken":"r"}"#)])
        let signIn = try await ToolSignIn.start(.cursor) { try service.send($0) }
        let page = try query(signIn.page)
        XCTAssertEqual(signIn.page.host, "cursor.com")
        XCTAssertNil(signIn.code)

        let token = try await signIn.token { _ in }
        XCTAssertEqual(token, "a.b.c")
        let poll = try query(XCTUnwrap(service.requests.last?.url))
        XCTAssertEqual(poll["uuid"], page["uuid"])
        // The page only gets the hash, the secret goes to the service
        let hash = Data(SHA256.hash(data: Data(try XCTUnwrap(poll["verifier"]).utf8))).base64EncodedString()
        XCTAssertEqual(hash.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: ""), page["challenge"])
        XCTAssertFalse(signIn.page.absoluteString.contains(try XCTUnwrap(poll["verifier"])))
    }

    func testGitHubShowsACodeAndSlowsDown() async throws {
        let service = Service([.success(device), .success(#"{"error":"authorization_pending"}"#), .success(#"{"error":"slow_down","interval":10}"#), .success(#"{"access_token":"ghu_1"}"#)])
        let signIn = try await ToolSignIn.start(.copilot) { try service.send($0) }
        XCTAssertEqual(signIn.code, "AB12-CD34")
        XCTAssertEqual(signIn.page.absoluteString, "https://github.com/login/device")

        let clock = Clock()
        let token = try await signIn.token { clock.waits.append($0) }
        XCTAssertEqual(token, "ghu_1")
        XCTAssertEqual(clock.waits, [5, 5, 10])
        let body = String(decoding: try XCTUnwrap(service.requests.last?.httpBody), as: UTF8.self)
        XCTAssertTrue(body.contains("device_code=dev%2F1"), body)
    }

    func testRefusedOnThePageEndsIt() async throws {
        let service = Service([.success(device), .success(#"{"error":"access_denied"}"#)])
        let signIn = try await ToolSignIn.start(.copilot) { try service.send($0) }
        await assertExpired(signIn)
        XCTAssertEqual(service.requests.count, 2)
    }

    func testNobodySignsIn() async throws {
        let signIn = ToolSignIn(page: URL(string: "https://example.com")!, interval: 5, lifetime: 20) { .waiting }
        await assertExpired(signIn)
    }

    func testAPageElsewhereIsNotOpened() async {
        let service = Service([.success(device.replacingOccurrences(of: "https://github.com", with: "https://example.com"))])
        do {
            _ = try await ToolSignIn.start(.copilot) { try service.send($0) }
            XCTFail("accepted")
        } catch { XCTAssertEqual(error as? ToolError, .unreadable) }
    }

    /// The figures of an account from the browser never come from the login the tool has on this Mac
    func testOnlyTheGivenTokenIsUsed() async throws {
        let service = Service([.failure(ToolError.loginExpired)])
        let client = CopilotClient(token: "ghu_mine", environment: ["XDG_CONFIG_HOME": "/nowhere"], send: { try service.send($0) })
        do {
            _ = try await client.fetch()
            XCTFail("no error")
        } catch { XCTAssertEqual(error as? ToolError, .loginExpired) }
        XCTAssertEqual(service.requests.map { $0.value(forHTTPHeaderField: "Authorization") }, ["Bearer ghu_mine"])

        let cursor = CursorClient(token: "not a token", cliToken: { XCTFail("read the CLI's login"); return nil }, send: { try service.send($0) })
        do {
            _ = try await cursor.fetch()
            XCTFail("no error")
        } catch { XCTAssertEqual(error as? ToolError, .loginExpired) }
    }

    func testSourceIDs() {
        // The last figures are stored under these
        XCTAssertEqual(ToolSource(tool: .cursor).id, "cursor")
        let id = UUID()
        XCTAssertEqual(ToolSource(tool: .copilot, loginID: id).id, "copilot.\(id.uuidString)")
    }

    private func assertExpired(_ signIn: ToolSignIn) async {
        do {
            _ = try await signIn.token { _ in }
            XCTFail("no error")
        } catch { XCTAssertEqual(error as? ToolError, .loginExpired) }
    }

    private func query(_ url: URL) throws -> [String: String] {
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }
}
