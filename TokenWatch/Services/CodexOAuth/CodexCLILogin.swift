//
//  CodexCLILogin.swift
//  TokenWatch
//

import Foundation
import OSLog

/// Uses the login Codex already has on this Mac, the way `ClaudeCodeSyncService` does for Claude
/// Code. No token is copied: the account stores `credential` as a marker and every fetch reads the
/// file again, so a login Codex has renewed is picked up on its own.
enum CodexCLILogin {
    /// Stands in for the session key of an account that follows Codex's own login
    static let credential = "codex-cli"

    private static let loggedOutKey = "codexCLI.userLoggedOut"

    private static var authFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/auth.json")
    }

    /// The login as it is on disk, run out or not
    private static func stored() -> CodexCLICredentials? {
        (try? Data(contentsOf: authFile)).flatMap { CodexCLICredentials(authFile: $0) }
    }

    /// nil when there is no login or its access token has run out
    static func read() -> CodexCLICredentials? {
        stored().flatMap { $0.isUsable() ? $0 : nil }
    }

    /// The access token to fetch with. One that has run out is renewed by Codex first. If that fails
    /// the old one is returned anyway: the server then tells a dead login from being offline.
    @MainActor
    static func accessToken() async -> String? {
        guard let login = stored() else { return nil }
        guard !login.isUsable(), !DemoRun.isOn else { return login.accessToken }
        let renewed = await CodexCLIRenewal.shared.renew { read() != nil }
        Logger.api.notice("Codex: access token ran out, renewed by Codex: \(renewed)")
        return stored()?.accessToken
    }

    static var isAvailable: Bool { read() != nil }

    /// Add (or convert) the account Codex is signed in to, and put it on show
    /// - Returns: false when there is no usable login to take
    @MainActor @discardableResult
    static func signIn() -> Bool {
        guard let login = read() else { return false }
        // Same identity as a browser login, so the two never list one account twice
        UserSettings.shared.addCodexAccount(Account(
            sessionKey: credential,
            organizationId: login.email.isEmpty ? login.accountId : login.email,
            organizationName: login.email.isEmpty ? "Codex" : login.email,
            provider: .codex,
            workspaceId: login.accountId.isEmpty ? nil : login.accountId
        ))
        UserDefaults.standard.removeObject(forKey: loggedOutKey)
        Logger.settings.notice("Codex: using the login Codex has on this Mac")
        return true
    }

    /// At launch: take Codex's login when there is no Codex account and the user did not log out
    @MainActor
    static func signInOnLaunchIfNeeded() -> Bool {
        guard UserSettings.shared.codexAccounts.isEmpty,
              !UserDefaults.standard.bool(forKey: loggedOutKey) else { return false }
        return signIn()
    }

    /// Left out in the welcome window, which has to stick like logging out
    static func decline() { UserDefaults.standard.set(true, forKey: loggedOutKey) }

    /// Log out of this app only. Codex's own login is untouched.
    @MainActor
    static func logOut(_ account: Account) {
        UserSettings.shared.removeCodexAccount(account)
        if UserSettings.shared.codexAccounts.isEmpty {
            UserDefaults.standard.set(true, forKey: loggedOutKey)
        }
    }
}
