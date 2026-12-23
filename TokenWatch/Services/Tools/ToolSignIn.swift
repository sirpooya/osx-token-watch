//
//  ToolSignIn.swift
//  TokenWatch
//

import CryptoKit
import Foundation

/// A login of Cursor or GitHub Copilot made in the browser for this app. Kept in our own Keychain item.
nonisolated struct ToolLogin: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let tool: Tool
    var token: String
    /// The email or user name it belongs to
    var name: String?
}

/// Where a tool's figures come from: the login the tool itself has on this Mac, or one made in the browser
nonisolated struct ToolSource: Hashable, Identifiable, Sendable {
    let tool: Tool
    /// nil for the login on this Mac
    var loginID: UUID?

    /// Stored in the settings with the last figures, so it stays as it is
    var id: String { loginID.map { "\(tool.rawValue).\($0.uuidString)" } ?? tool.rawValue }
}

/// Signing in to a tool with the browser. Nothing comes back to this Mac: the service is asked again and again whether
/// the page has been finished, so the page can be opened in any browser.
nonisolated struct ToolSignIn: Sendable {
    typealias Send = @Sendable (URLRequest) async throws -> Data

    enum Answer: Equatable, Sendable {
        case waiting
        /// Asked too often. Seconds to wait from now on, nil when the service does not say.
        case slower(TimeInterval?)
        case token(String)
    }

    /// The page to sign in on
    let page: URL
    /// To be typed on that page. Only GitHub wants one.
    var code: String?
    var interval: TimeInterval
    /// How long the page can be used
    var lifetime: TimeInterval
    let ask: @Sendable () async throws -> Answer

    /// Gemini is not one of them: Google closed this to personal accounts and only lets its own apps ask
    static func isPossible(with tool: Tool) -> Bool { tool != .gemini }

    static func start(_ tool: Tool, send: @escaping Send = { try await ToolRequest.send($0) }) async throws -> ToolSignIn {
        switch tool {
        case .cursor: return cursor(send: send)
        case .copilot: return try await gitHub(send: send)
        case .gemini: throw ToolError.notSignedIn
        }
    }

    /// Waits until the page is finished. A lost connection in between does not end it.
    func token(sleep: @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }) async throws -> String {
        var interval = interval, waited: TimeInterval = 0, failures = 0
        while waited < lifetime {
            try await sleep(interval)
            waited += interval
            do {
                switch try await ask() {
                case .waiting: break
                case .slower(let seconds): interval = max(seconds ?? 0, interval + 5)
                case .token(let token): return token
                }
                failures = 0
            } catch let error as ToolError where error == .loginExpired {
                // Refused on the page, or the page has run out
                throw error
            } catch {
                try Task.checkCancellation()
                failures += 1
                if failures == 5 { throw error }
            }
        }
        throw ToolError.loginExpired
    }

    // MARK: - Cursor

    /// The way its own CLI signs in
    private static func cursor(send: @escaping Send) -> ToolSignIn {
        let verifier = base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        let id = UUID().uuidString.lowercased()
        let page = URL(string: "https://cursor.com/loginDeepControl?challenge=\(challenge)&uuid=\(id)&mode=login&redirectTarget=cli")!
        let poll = URL(string: "https://api2.cursor.sh/auth/poll?uuid=\(id)&verifier=\(verifier)")!
        return ToolSignIn(page: page, interval: 2, lifetime: 15 * 60) {
            struct Login: Decodable { let accessToken: String }
            do {
                let data = try await send(URLRequest(url: poll))
                guard let login = try? JSONDecoder().decode(Login.self, from: data), !login.accessToken.isEmpty else { throw ToolError.unreadable }
                return .token(login.accessToken)
            } catch ToolError.http(404) {
                return .waiting
            } catch ToolError.rateLimited {
                return .slower(nil)
            }
        }
    }

    // MARK: - GitHub

    /// Public id of GitHub's own Copilot plugin for editors. The usage is only told to a login of such an app.
    private static let gitHubApp = "Iv1.b507a08c87ecfe98"

    /// GitHub's device flow: a page that is the same for everybody, and a code to type on it
    private static func gitHub(send: @escaping Send) async throws -> ToolSignIn {
        struct Device: Decodable { let device_code, user_code, verification_uri: String; let expires_in, interval: Double? }
        let data = try await send(form("https://github.com/login/device/code", ["client_id": gitHubApp, "scope": "read:user"]))
        guard let device = try? JSONDecoder().decode(Device.self, from: data),
              let page = URL(string: device.verification_uri), page.scheme == "https", page.host == "github.com" else { throw ToolError.unreadable }

        return ToolSignIn(page: page, code: device.user_code, interval: max(device.interval ?? 5, 1), lifetime: device.expires_in ?? 900) {
            struct Reply: Decodable { let access_token, error: String?; let interval: Double? }
            let data = try await send(form("https://github.com/login/oauth/access_token", [
                "client_id": gitHubApp, "device_code": device.device_code, "grant_type": "urn:ietf:params:oauth:grant-type:device_code"
            ]))
            guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw ToolError.unreadable }
            if let token = reply.access_token, !token.isEmpty { return .token(token) }
            switch reply.error {
            case "authorization_pending": return .waiting
            case "slow_down": return .slower(reply.interval)
            case "expired_token", "access_denied": throw ToolError.loginExpired
            default: throw ToolError.unreadable
            }
        }
    }

    private static func form(_ address: String, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: address)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(fields.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
        }.joined(separator: "&").utf8)
        return request
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
