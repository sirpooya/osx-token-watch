//
//  CodexCLICredentials.swift
//  TokenWatch
//

import Foundation

/// What the app needs from the login file Codex keeps on this Mac (`~/.codex/auth.json`).
///
/// Read only, always. Codex renews this login itself, and its refresh token is single use: spending
/// it here would sign the user out of Codex. The access token lives for days, and once it has run out
/// `CodexCLIRenewal` has Codex renew it.
struct CodexCLICredentials: Equatable {
    let accessToken: String
    let email: String
    let accountId: String
    let expiresAt: Date

    /// nil for a missing or unreadable file, or an API key login (no usage limits to show)
    init?(authFile data: Data) {
        guard let file = try? JSONDecoder().decode(AuthFile.self, from: data),
              let tokens = file.tokens,
              let expiresAt = jwtExpiry(from: tokens.access_token) else { return nil }
        accessToken = tokens.access_token
        email = Self.email(fromIDToken: tokens.id_token ?? "") ?? ""
        accountId = tokens.account_id ?? ""
        self.expiresAt = expiresAt
    }

    func isUsable(now: Date = Date()) -> Bool {
        expiresAt > now.addingTimeInterval(60)
    }

    private struct AuthFile: Decodable {
        struct Tokens: Decodable {
            let access_token: String
            let id_token: String?
            let account_id: String?
        }
        let tokens: Tokens?
    }

    private static func email(fromIDToken token: String) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return claims["email"] as? String
    }
}
