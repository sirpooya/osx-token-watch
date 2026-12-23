//
//  ClaudeOAuthCoordinator.swift
//  TokenWatch
//

import AppKit
import Combine
import Foundation
import OSLog

/// Claude OAuth login coordinator
///
/// Orchestrates the "Sign in with Claude" flow: browser authorization, localhost callback, code for token exchange,
/// profile fetch, then the refresh_token into the account. It fully sidesteps embedded WKWebView's limits on Google
/// and passkey logins (Issue #49).
///
/// Credential convention: the refresh_token (sk-ant-ort01-...) goes into `Account.sessionKey`, and
/// `organizationId` holds the organization uuid (the same dedupe identity as older cookie accounts, which eases migration).
@MainActor
final class ClaudeOAuthCoordinator: ObservableObject {

    enum LoginState: Equatable {
        case starting
        case waitingForBrowser
        case exchanging
        case success(accountName: String)
        case failed(message: String)
    }

    @Published private(set) var loginState: LoginState = .starting

    private let server = OAuthCallbackServer()
    private var pkce: PKCECodes?
    private var redirectURI = ""
    private(set) var authorizeURL: URL?
    var onAccountCreated: ((Account) -> Void)?
    private var timeoutTask: Task<Void, Never>?
    private var finished = false

    /// Nothing is on screen meanwhile, so it can be long
    private let loginTimeout: TimeInterval = 15 * 60

    // MARK: - Public

    /// - Parameter copiesLink: puts the link on the clipboard instead of opening the default browser
    func start(copiesLink: Bool = false, onAccountCreated: ((Account) -> Void)? = nil) {
        self.onAccountCreated = onAccountCreated
        finished = false
        loginState = .starting

        #if DEBUG
        // The demo has no server and no browser: a made-up account comes back after a moment
        if DemoRun.isOn {
            authorizeURL = URL(string: "https://example.com/login")
            loginState = .waitingForBrowser
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled, let self else { return }
                let account = UserSettings.shared.storeLogin(Account(
                    sessionKey: "fake-browser", organizationId: "demo-browser", organizationName: "browser@example.com",
                    provider: .claude))
                loginState = .success(accountName: account.displayName)
                onAccountCreated?(account)
                finishCleanup()
            }
            return
        }
        #endif

        let pkce = PKCECodes()
        self.pkce = pkce

        let ports = [ClaudeOAuthConfig.primaryPort, ClaudeOAuthConfig.fallbackPort]
        guard let port = server.start(ports: ports, onCallback: { [weak self] query in
            Task { @MainActor in self?.handleCallback(query) }
        }) else {
            fail(L.WebLogin.claudeOAuthPortBusy)
            return
        }
        redirectURI = ClaudeOAuthConfig.redirectURI(port: port)

        guard let url = buildAuthorizeURL(pkce: pkce, redirectURI: redirectURI) else {
            fail(L.WebLogin.codexOAuthFailed)
            return
        }
        authorizeURL = url
        loginState = .waitingForBrowser
        handOut(copiesLink: copiesLink)
        Logger.settings.notice("ClaudeOAuth: handed out the login page and is waiting for authorization (callback port \(port))")
    }

    /// The page is out there and nobody has finished it yet
    var isWaiting: Bool { loginState == .waitingForBrowser && !finished }

    /// Opens the page or copies its link. Asked again, the same page is handed out and the time starts anew.
    func handOut(copiesLink: Bool) {
        guard let url = authorizeURL else { return }
        if copiesLink { LoginBrowser.copy(url) } else { LoginBrowser.open(url) }
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((self?.loginTimeout ?? 300) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.failIfPending(L.WebLogin.codexOAuthTimeout)
        }
    }

    func reopenBrowser() {
        guard let url = authorizeURL, !finished else { return }
        LoginBrowser.open(url)
    }

    /// Manual fallback (Issue #68): takes the callback link the user pastes back from the browser address bar,
    /// parses the code and state out of it and follows exactly the same path as the automatic loopback callback
    /// (state validation included, exchanging the token with the same loopback redirect_uri, with no need to reopen the browser).
    /// For environments where the browser has already reached the localhost callback page but the local callback server never sees the request (some Chromium variants, for instance).
    /// - Returns: whether a code was parsed and the rest of the flow started; false means the pasted content held no usable code.
    @discardableResult
    func submitManualCallback(_ pasted: String) -> Bool {
        guard !finished else { return false }
        let query = Self.parseManualCallback(pasted)
        // handleCallback is called when there is a code or an error: the error case gives it an accurate failure reason,
        // and when there is neither (invalid pasted content) it returns false so the UI can inline a prompt to paste the full link again.
        guard query["code"] != nil || query["error"] != nil else {
            Logger.settings.error("ClaudeOAuth: no code could be parsed out of the pasted content")
            return false
        }
        Logger.settings.notice("ClaudeOAuth: completed sign in using the manually pasted callback link")
        handleCallback(query)
        return true
    }

    /// Also drops an answer that is still on its way
    func cancel() {
        finishCleanup()
    }

    // MARK: - Private

    private func buildAuthorizeURL(pkce: PKCECodes, redirectURI: String) -> URL? {
        var comps = URLComponents(string: ClaudeOAuthConfig.authorizeURL)
        comps?.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: ClaudeOAuthConfig.clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: ClaudeOAuthConfig.scope),
            URLQueryItem(name: "code_challenge", value: pkce.codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: pkce.state)
        ]
        return comps?.url
    }

    /// Parse the OAuth callback parameters (code and state) out of what the user pasted.
    /// Three shapes are accepted: a full callback URL (with ?code=...&state=...), `code#state`, and a bare code.
    static func parseManualCallback(_ raw: String) -> [String: String] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [:] }

        // 1) A URL with a query: always parse the query (code / state / error, with queryItems already percent decoded),
        //    so the whole URL is not mistaken for the code (when consent is denied, for instance, the callback carries an error and no code).
        if let items = URLComponents(string: text)?.queryItems, !items.isEmpty {
            var result: [String: String] = [:]
            for key in ["code", "state", "error"] {
                if let value = items.first(where: { $0.name == key })?.value, !value.isEmpty {
                    result[key] = value
                }
            }
            return result
        }

        // 2) The `code#state` shape
        if text.contains("#"), !text.contains("?"), !text.contains("/") {
            let parts = text.split(separator: "#", maxSplits: 1).map(String.init)
            var result = ["code": parts[0]]
            if parts.count > 1, !parts[1].isEmpty { result["state"] = parts[1] }
            return result
        }

        // 3) A bare code (no state; handleCallback's state validation catches it and prompts for the full link)
        return ["code": text]
    }

    private func handleCallback(_ query: [String: String]) {
        guard !finished else { return }

        guard let returnedState = query["state"], returnedState == pkce?.state else {
            Logger.settings.error("ClaudeOAuth: state validation failed")
            fail(L.WebLogin.codexOAuthFailed)
            return
        }
        if let error = query["error"] {
            Logger.settings.error("ClaudeOAuth: the authorization server returned an error \(error)")
            fail(L.WebLogin.codexOAuthFailed)
            return
        }
        guard let code = query["code"], let pkce = pkce else {
            fail(L.WebLogin.codexOAuthFailed)
            return
        }

        loginState = .exchanging
        ClaudeOAuthService.exchangeCode(
            code: code,
            state: returnedState,
            codeVerifier: pkce.codeVerifier,
            redirectURI: redirectURI
        ) { [weak self] result in
            Task { @MainActor in self?.handleTokens(result) }
        }
    }

    private func handleTokens(_ result: Result<ClaudeOAuthTokens, Error>) {
        guard !finished else { return }

        switch result {
        case .failure(let error):
            Logger.settings.error("ClaudeOAuth: token exchange failed \(error.localizedDescription)")
            fail(L.WebLogin.codexOAuthFailed)

        case .success(let tokens):
            guard !tokens.refreshToken.isEmpty else {
                Logger.settings.error("ClaudeOAuth: response is missing refresh_token")
                fail(L.WebLogin.codexOAuthFailed)
                return
            }
            // Fetch the profile to complete the account info (email, organization uuid); a failure does not block the login
            ClaudeOAuthService.fetchProfile(accessToken: tokens.accessToken) { [weak self] profile in
                Task { @MainActor in self?.createAccount(tokens: tokens, profile: profile) }
            }
        }
    }

    private func createAccount(tokens: ClaudeOAuthTokens, profile: Result<(email: String, orgId: String, orgName: String, tier: String, rateLimitTier: String), Error>) {
        guard !finished else { return }

        var email = ""
        var orgId = ""
        if case .success(let p) = profile {
            email = p.email
            orgId = p.orgId
        }
        let displayName = email.isEmpty ? "Claude" : email
        // organizationId holds the organization uuid (falling back to the email), the same dedupe identity as older cookie accounts
        let stableOrgId = orgId.isEmpty ? email : orgId

        let account = UserSettings.shared.storeLogin(Account(
            sessionKey: tokens.refreshToken,
            organizationId: stableOrgId,
            organizationName: displayName,
            alias: nil,
            provider: .claude
        ))
        // For the popover title; a browser login has no Keychain entry to read the plan from
        if case .success(let p) = profile {
            UserSettings.shared.recordPlan(for: account.id, tier: p.tier, rateLimitTier: p.rateLimitTier, team: p.orgName)
        }

        loginState = .success(accountName: account.displayName)
        server.finish(success: true)
        onAccountCreated?(account)
        Logger.settings.notice("ClaudeOAuth: account created - \(account.displayName)")
        finishCleanup()
    }

    private func fail(_ message: String) {
        loginState = .failed(message: message)
        finishCleanup()
    }

    private func failIfPending(_ message: String) {
        guard !finished else { return }
        fail(message)
    }

    private func finishCleanup() {
        finished = true
        cleanup()
    }

    private func cleanup() {
        timeoutTask?.cancel()
        timeoutTask = nil
        // Only counts when there was no success
        server.finish(success: false)
        server.stop()
    }
}
