//
//  GeminiClient.swift
//  TokenWatch
//

import Foundation

/// Gemini usage with the Google login the Gemini CLI has on this Mac, or else the Antigravity CLI. Since June 2026
/// Google only lets business accounts sign in to the first one, everybody else was moved to Antigravity.
nonisolated struct GeminiClient: ToolClient {
    typealias Send = @Sendable (URLRequest) async throws -> Data

    private let home: URL
    /// "/", where Homebrew and npm put the Gemini CLI
    private let root: URL
    /// Antigravity's Keychain items, by account name
    private let itemIsReadable: @Sendable (String) -> Bool
    private let itemSecret: @Sendable (String) -> String?
    private let send: Send

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        root: URL = URL(fileURLWithPath: "/"),
        itemIsReadable: @escaping @Sendable (String) -> Bool = { ForeignKeychainItem(service: "gemini", account: $0).isReadable },
        itemSecret: @escaping @Sendable (String) -> String? = { ForeignKeychainItem(service: "gemini", account: $0).secret() },
        send: @escaping Send = { try await ToolRequest.send($0) }
    ) {
        self.home = home
        self.root = root
        self.itemIsReadable = itemIsReadable
        self.itemSecret = itemSecret
        self.send = send
    }

    var isFound: Bool {
        hasGeminiLogin || FileManager.default.fileExists(atPath: antigravityFile.path) || antigravityAccounts.contains(where: itemIsReadable)
    }

    func fetch() async throws -> ToolUsage {
        var error = ToolError.notSignedIn
        if hasGeminiLogin {
            do {
                return try await fetchGemini()
            } catch ToolError.loginExpired {
                // A personal login from before June 2026 stays on disk and never works again
                error = .loginExpired
            }
        }
        for read in [{ try? Data(contentsOf: antigravityFile) }, antigravityItem] {
            // Off the caller's actor: this can wait for another program
            guard let login = await Task.detached(operation: { read() }).value else { continue }
            do {
                return try await fetchAntigravity((try? Self.object(login)) ?? [:])
            } catch ToolError.loginExpired {
                error = .loginExpired
            }
        }
        throw error
    }

    // MARK: - Gemini CLI

    private var geminiLogin: URL { home.appendingPathComponent(".gemini/oauth_creds.json") }

    var hasGeminiLogin: Bool {
        guard FileManager.default.fileExists(atPath: geminiLogin.path) else { return false }
        // With an API key or Vertex AI the file can still be there from an earlier login
        let settings = Self.object(at: home.appendingPathComponent(".gemini/settings.json"))
        let auth = (settings?["security"] as? [String: Any])?["auth"] as? [String: Any]
        let type = auth?["selectedType"] as? String
        return type == nil || type == "oauth-personal"
    }

    private func fetchGemini() async throws -> ToolUsage {
        let login = Self.object(at: geminiLogin) ?? [:]
        let token = try await geminiToken(login)
        let service = "https://cloudcode-pa.googleapis.com/v1internal"
        let load = try Self.object(await post("\(service):loadCodeAssist", token: token, body: [
            "metadata": ["ideType": "GEMINI_CLI", "pluginType": "GEMINI"]
        ]))
        let project = load["cloudaicompanionProject"] as? String
        let quota = try await post("\(service):retrieveUserQuota", token: token, body: project.map { ["project": $0] } ?? [:])
        let accounts = Self.object(at: home.appendingPathComponent(".gemini/google_accounts.json"))
        return ToolUsage(limits: try Self.geminiLimits(quota),
                         plan: Self.tierName(load["paidTier"]) ?? Self.tierName(load["currentTier"]),
                         account: Self.email(idToken: login["id_token"]) ?? accounts?["active"] as? String)
    }

    /// The CLI's own token lasts an hour and is only renewed while the CLI runs, so an old one is renewed here
    private func geminiToken(_ login: [String: Any]) async throws -> String {
        let expiry = (login["expiry_date"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
        if let token = login["access_token"] as? String, !Self.isOver(expiry) { return token }
        guard let refreshToken = login["refresh_token"] as? String else { throw ToolError.loginExpired }
        return try await GeminiTokenRenewal.shared.token(for: refreshToken, home: home, root: root, send: send)
    }

    /// The fullest bucket of each model family. Every model has its own, some have several.
    static func geminiLimits(_ answer: Data) throws -> [ToolLimit] {
        let buckets = try object(answer)["buckets"] as? [[String: Any]] ?? []
        func family(_ name: String) -> [[String: Any]] {
            buckets.filter { ($0["modelId"] as? String)?.lowercased().contains(name) == true }
        }
        return try limits([
            fullest(family("pro"), kind: .geminiPro, window: 24 * 3600),
            fullest(family("flash"), kind: .geminiFlash, window: 24 * 3600)
        ])
    }

    // MARK: - Antigravity CLI

    /// Only used where there is no Keychain, or by an older version
    private var antigravityFile: URL { home.appendingPathComponent(".gemini/antigravity-cli/antigravity-oauth-token") }

    /// Since 1.5.30 it signs in to a second item, and an empty file says that it is the one in use
    private var antigravityAccounts: [String] {
        let usesNewItem = FileManager.default.fileExists(atPath: home.appendingPathComponent(".gemini/antigravity-unified-session").path)
        return usesNewItem ? ["antigravity-unified", "antigravity"] : ["antigravity", "antigravity-unified"]
    }

    private func antigravityItem() -> Data? {
        guard let secret = antigravityAccounts.lazy.compactMap(itemSecret).first else { return nil }
        // Its Keychain library (go-keyring) wraps what it saves
        let prefix = "go-keyring-base64:"
        return secret.hasPrefix(prefix) ? Data(base64Encoded: String(secret.dropFirst(prefix.count))) : Data(secret.utf8)
    }

    private func fetchAntigravity(_ login: [String: Any]) async throws -> ToolUsage {
        let tokens = login["token"] as? [String: Any] ?? login
        guard let token = tokens["access_token"] as? String,
              !Self.isOver(ToolRequest.date(tokens["expiry"] as? String)) else { throw ToolError.loginExpired }

        // Google leaves the Gemini limits out for an old CLI, and for a personal login that does not say it is one
        var headers = ["User-Agent": "antigravity/cli/1.5.30 (aidev_client; os_type=darwin; arch=arm64)"]
        if login["auth_method"] as? String == "consumer" { headers["X-Aicode-Account-Track"] = "consumer" }

        let service = "https://daily-cloudcode-pa.googleapis.com/v1internal"
        let load = try Self.object(await post("\(service):loadCodeAssist", token: token, headers: headers, body: [
            "metadata": ["ideType": "ANTIGRAVITY"]
        ]))
        guard let project = load["cloudaicompanionProject"] as? String else { throw ToolError.unreadable }
        let quota = try await post("\(service):retrieveUserQuotaSummary", token: token, headers: headers, body: ["project": project])
        // The current tier is no plan here, its name is just "Antigravity"
        return ToolUsage(limits: try Self.antigravityLimits(quota), plan: Self.tierName(load["paidTier"]),
                         account: login["id_token_email"] as? String ?? Self.email(idToken: login["id_token"]))
    }

    /// The fullest bucket of each window. Gemini and the other models Antigravity offers are separate groups.
    static func antigravityLimits(_ answer: Data) throws -> [ToolLimit] {
        let groups = try object(answer)["groups"] as? [[String: Any]] ?? []
        let buckets = groups.flatMap { $0["buckets"] as? [[String: Any]] ?? [] }.filter { $0["disabled"] as? Bool != true }
        func window(_ name: String) -> [[String: Any]] {
            buckets.filter { ($0["window"] as? String)?.lowercased() == name }
        }
        return try limits([
            fullest(window("5h"), kind: .geminiFiveHour, window: 5 * 3600),
            fullest(window("weekly"), kind: .geminiWeekly, window: 7 * 24 * 3600)
        ])
    }

    // MARK: - Shared

    private static func fullest(_ buckets: [[String: Any]], kind: ToolLimit.Kind, window: TimeInterval) -> ToolLimit? {
        buckets.compactMap { bucket -> ToolLimit? in
            guard let left = bucket["remainingFraction"] as? Double else { return nil }
            // A limit nobody has used yet can come with the year 1 or 1970
            let reset = ToolRequest.date(bucket["resetTime"] as? String).flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil }
            return ToolLimit(kind: kind, percentage: min(max((1 - left) * 100, 0), 100), resetsAt: reset, window: window)
        }
        .max { $0.percentage < $1.percentage }
    }

    private static func limits(_ found: [ToolLimit?]) throws -> [ToolLimit] {
        let limits = found.compactMap { $0 }
        guard !limits.isEmpty else { throw ToolError.unreadable }
        return limits
    }

    private func post(_ address: String, token: String, headers: [String: String] = [:], body: [String: Any]) async throws -> Data {
        guard let url = URL(string: address) else { throw ToolError.unreadable }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = headers
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(request)
    }

    fileprivate static func object(_ data: Data) throws -> [String: Any] {
        // JSON5, because the CLI allows comments in its settings
        guard let object = try? JSONSerialization.jsonObject(with: data, options: .json5Allowed) as? [String: Any]
        else { throw ToolError.unreadable }
        return object
    }

    private static func object(at file: URL) -> [String: Any]? {
        (try? Data(contentsOf: file)).flatMap { try? object($0) }
    }

    private static func tierName(_ tier: Any?) -> String? { (tier as? [String: Any])?["name"] as? String }

    /// Over, or so close to it that the request could come too late
    fileprivate static func isOver(_ expiry: Date?) -> Bool { expiry.map { $0.timeIntervalSinceNow < 60 } ?? false }

    private static func email(idToken: Any?) -> String? {
        guard let parts = (idToken as? String)?.split(separator: "."), parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        return Data(base64Encoded: payload).flatMap { try? object($0) }?["email"] as? String
    }
}

/// Renews the Gemini CLI's token the way the CLI does, and keeps the result in memory only. This does not sign the
/// CLI out: Google's refresh tokens can be used again and again.
private actor GeminiTokenRenewal {
    static let shared = GeminiTokenRenewal()

    private var renewed: [String: (token: String, expiry: Date)] = [:]

    func token(for refreshToken: String, home: URL, root: URL, send: GeminiClient.Send) async throws -> String {
        if let known = renewed[refreshToken], !GeminiClient.isOver(known.expiry) { return known.token }
        guard let app = Self.installedApp(home: home, root: root),
              let url = URL(string: "https://oauth2.googleapis.com/token") else { throw ToolError.loginExpired }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let fields = ["client_id": app.id, "client_secret": app.secret, "refresh_token": refreshToken, "grant_type": "refresh_token"]
        request.httpBody = Data(fields.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
        }.joined(separator: "&").utf8)

        let answer: [String: Any]
        do {
            answer = try GeminiClient.object(await send(request))
        } catch ToolError.http(400) {
            // What Google says when a login was withdrawn
            throw ToolError.loginExpired
        }
        guard let token = answer["access_token"] as? String else { throw ToolError.unreadable }
        renewed[refreshToken] = (token, Date().addingTimeInterval(answer["expires_in"] as? Double ?? 3600))
        return token
    }

    /// The id and secret the CLI introduces itself to Google with. They are read from the installed CLI, never kept
    /// in our source. A `gemini` that is not a link into its package (pnpm, Volta) is not followed.
    private static func installedApp(home: URL, root: URL) -> (id: String, secret: String)? {
        func contents(_ folder: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }
        let folders = ["opt/homebrew/bin", "usr/local/bin"].map { root.appendingPathComponent($0) }
            + [".local/bin", ".npm-global/bin", ".bun/bin"].map { home.appendingPathComponent($0) }
            + contents(home.appendingPathComponent(".nvm/versions/node")).map { $0.appendingPathComponent("bin") }
            + contents(home.appendingPathComponent(".local/share/fnm/node-versions")).map { $0.appendingPathComponent("installation/bin") }

        for folder in folders {
            let bundle = folder.appendingPathComponent("gemini").resolvingSymlinksInPath().deletingLastPathComponent()
            guard bundle.lastPathComponent == "bundle" else { continue }
            for file in contents(bundle) where file.pathExtension == "js" {
                guard let code = try? Data(contentsOf: file, options: .mappedIfSafe),
                      let id = quoted("OAUTH_CLIENT_ID", in: code),
                      let secret = quoted("OAUTH_CLIENT_SECRET", in: code) else { continue }
                return (id, secret)
            }
        }
        return nil
    }

    /// The text in `NAME = "text"`
    private static func quoted(_ name: String, in code: Data) -> String? {
        guard let start = code.range(of: Data("\(name) = ".utf8))?.upperBound else { return nil }
        let parts = String(decoding: code[start...].prefix(200), as: UTF8.self)
            .split(omittingEmptySubsequences: false) { $0 == "\"" || $0 == "'" }
        return parts.count > 2 ? String(parts[1]) : nil
    }
}
