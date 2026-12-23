//
//  CopilotClient.swift
//  TokenWatch
//

import Foundation

/// GitHub Copilot, with the login an editor plugin or the Copilot CLI keeps in a plain file.
/// VS Code and, unless told otherwise, the CLI keep theirs in Keychain items only they may read, so reading those
/// would raise a password prompt. They are left out on purpose.
nonisolated struct CopilotClient: ToolClient {
    /// Of a login made in the browser. Then nothing on this Mac is read.
    var token: String?
    var home = FileManager.default.homeDirectoryForCurrentUser
    var environment = ProcessInfo.processInfo.environment
    var send: @Sendable (URLRequest) async throws -> Data = { try await ToolRequest.send($0) }

    var isFound: Bool { !tokens.isEmpty }

    func fetch() async throws -> ToolUsage {
        var failure = ToolError.notSignedIn
        // An editor no longer used leaves its dead login behind, so the next one gets a try
        for token in tokens {
            var request = URLRequest(url: URL(string: "https://api.github.com/copilot_internal/user")!)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            do {
                return try Self.usage(from: await send(request))
            } catch ToolError.loginExpired {
                failure = .loginExpired
            }
        }
        throw failure
    }

    // MARK: - Login

    private var tokens: [String] {
        if let token { return [token] }
        let configs = [folder("XDG_CONFIG_HOME"), home.appendingPathComponent(".config")].compactMap { $0 }
        let editors = configs.flatMap { config in
            ["apps.json", "hosts.json"].flatMap { name in
                Self.editorTokens(in: Self.json(config.appendingPathComponent("github-copilot/\(name)")))
            }
        }
        let cli = (folder("COPILOT_HOME") ?? home.appendingPathComponent(".copilot")).appendingPathComponent("config.json")
        var seen = Set<String>()
        return (editors + [Self.cliToken(in: Self.json(cli))].compactMap { $0 }).filter { seen.insert($0).inserted }
    }

    private func folder(_ variable: String) -> URL? {
        environment[variable].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
    }

    /// The CLI's file starts with comments, which JSON5 allows
    private static func json(_ file: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data, options: .json5Allowed)) as? [String: Any] ?? [:]
    }

    /// hosts.json names an entry "github.com", apps.json "github.com:<app id>". An Enterprise server has its own
    /// name there, and its token must not go to github.com.
    private static func editorTokens(in file: [String: Any]) -> [String] {
        file.keys.sorted().filter { $0 == "github.com" || $0.hasPrefix("github.com:") }.compactMap {
            nonEmpty((file[$0] as? [String: Any])?["oauth_token"])
        }
    }

    /// Only there when the user let the CLI save its login as plain text. Newer versions write `authTokens`.
    private static func cliToken(in file: [String: Any]) -> String? {
        guard let user = (file["lastLoggedInUser"] ?? file["last_logged_in_user"]) as? [String: Any],
              user["host"] as? String == "https://github.com", let login = user["login"] as? String else { return nil }
        let account = "https://github.com:\(login)"
        let new = (file["authTokens"] ?? file["auth_tokens"]) as? [String: Any]
        let old = (file["copilotTokens"] ?? file["copilot_tokens"]) as? [String: Any]
        return nonEmpty((new?[account] as? [String: Any])?["token"]) ?? nonEmpty(old?[account])
    }

    private static func nonEmpty(_ value: Any?) -> String? {
        (value as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: - Answer

    static func usage(from data: Data) throws -> ToolUsage {
        guard let answer = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              answer["copilot_plan"] is String || answer["quota_snapshots"] is [String: Any] else {
            throw ToolError.unreadable
        }
        let resetsAt = resetDate(in: answer)
        let window = resetsAt.flatMap(monthBefore)
        let limits = [(ToolLimit.Kind.copilotPremium, "premium_interactions"), (.copilotChat, "chat")].compactMap { kind, name in
            used(name, in: answer).map { ToolLimit(kind: kind, percentage: $0, resetsAt: resetsAt, window: window) }
        }
        return ToolUsage(limits: limits, plan: plan(in: answer), account: nonEmpty(answer["login"]))
    }

    /// nil when there is nothing to measure: unlimited, or not part of the plan (an entitlement of 0)
    private static func used(_ name: String, in answer: [String: Any]) -> Double? {
        let left: Double
        if let snapshot = (answer["quota_snapshots"] as? [String: Any])?[name] as? [String: Any] {
            guard snapshot["unlimited"] as? Bool != true,
                  let entitlement = number(snapshot["entitlement"]), entitlement > 0,
                  let percent = number(snapshot["percent_remaining"])
                    ?? number(snapshot["remaining"]).map({ $0 / entitlement * 100 }) else { return nil }
            left = percent
        } else {
            // How the free plan was reported before it had snapshots
            guard let total = number((answer["monthly_quotas"] as? [String: Any])?[name]), total > 0,
                  let remaining = number((answer["limited_user_quotas"] as? [String: Any])?[name]) else { return nil }
            left = remaining / total * 100
        }
        return min(100, max(0, 100 - left))
    }

    /// Some of them arrive as text
    private static func number(_ value: Any?) -> Double? {
        (value as? Double ?? (value as? String).flatMap(Double.init)).flatMap { $0.isFinite ? $0 : nil }
    }

    private static func resetDate(in answer: [String: Any]) -> Date? {
        for key in ["quota_reset_date_utc", "quota_reset_date", "limited_user_reset_date"] {
            guard let text = answer[key] as? String else { continue }
            // Mostly a bare day, which starts at midnight UTC
            if let date = ToolRequest.date(text) ?? ToolRequest.date(text + "T00:00:00Z") { return date }
        }
        return nil
    }

    /// The month that ends at the reset, 28 to 31 days
    private static func monthBefore(_ reset: Date) -> TimeInterval? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(byAdding: .month, value: -1, to: reset).map(reset.timeIntervalSince)
    }

    /// The names VS Code gives these ids. "individual_pro" is Pro+ there, plain Pro is "individual".
    private static func plan(in answer: [String: Any]) -> String? {
        switch answer["access_type_sku"] as? String {
        case "free_limited_copilot": return "Free"
        case "free_educational_quota": return "Student"
        case "no_access", "subscription_ended": return nil
        default: break
        }
        guard let id = nonEmpty(answer["copilot_plan"]) else { return nil }
        switch id {
        case "individual": return "Pro"
        case "individual_pro": return "Pro+"
        case "individual_edu": return "Student"
        default:
            let name = id.hasPrefix("individual_") ? String(id.dropFirst("individual_".count)) : id
            return name.split(separator: "_").map(\.capitalized).joined(separator: " ")
        }
    }
}
