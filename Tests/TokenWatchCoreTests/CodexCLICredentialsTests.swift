import XCTest
@testable import TokenWatchCore

final class CodexCLICredentialsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func jwt(_ claims: [String: Any]) -> String {
        let body = try! JSONSerialization.data(withJSONObject: claims).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "h.\(body).s"
    }

    private func file(expiresIn seconds: TimeInterval) -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "auth_mode": "chatgpt",
            "tokens": [
                "access_token": jwt(["exp": now.timeIntervalSince1970 + seconds]),
                "id_token": jwt(["email": "someone@example.com"]),
                "refresh_token": "rt.x", "account_id": "acc"
            ]
        ])
    }

    func testReadsAValidLogin() {
        let login = CodexCLICredentials(authFile: file(expiresIn: 3600))
        XCTAssertEqual(login?.isUsable(now: now), true)
        XCTAssertEqual(login?.email, "someone@example.com")
        XCTAssertEqual(login?.accountId, "acc")
    }

    func testExpiredLoginIsNotUsable() {
        XCTAssertEqual(CodexCLICredentials(authFile: file(expiresIn: -1))?.isUsable(now: now), false)
        XCTAssertEqual(CodexCLICredentials(authFile: file(expiresIn: 30))?.isUsable(now: now), false)
    }

    func testAPIKeyLoginAndGarbageAreIgnored() {
        XCTAssertNil(CodexCLICredentials(authFile: Data(#"{"OPENAI_API_KEY":"k","tokens":null}"#.utf8)))
        XCTAssertNil(CodexCLICredentials(authFile: Data("nope".utf8)))
    }
}
