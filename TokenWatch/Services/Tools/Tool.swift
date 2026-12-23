//
//  Tool.swift
//  TokenWatch
//

import Foundation

/// The coding tools beside Claude and Codex. They are simpler than those two: a few limits that are only a percentage.
/// So they are not `ProviderType`s. The login is the one the tool itself has on this Mac, or one made in the browser.
nonisolated enum Tool: String, Codable, CaseIterable, Identifiable, Sendable {
    case cursor, gemini, copilot

    var id: String { rawValue }

    /// Brand names, not localized
    var displayName: String {
        switch self {
        case .cursor: return "Cursor"
        case .gemini: return "Gemini"
        case .copilot: return "GitHub Copilot"
        }
    }

    var client: ToolClient { client(token: nil) }

    /// - Parameter token: of a login made in the browser. nil uses the one the tool has on this Mac.
    func client(token: String?) -> ToolClient {
        switch self {
        case .cursor: return CursorClient(token: token)
        case .gemini: return GeminiClient()
        case .copilot: return CopilotClient(token: token)
        }
    }
}

/// One limit of a tool
nonisolated struct ToolLimit: Codable, Equatable, Identifiable, Sendable {
    /// Stored in the settings (which ones are ticked), so the raw values stay as they are
    enum Kind: String, Codable, CaseIterable, Sendable {
        /// What the plan includes per billing month, and what is paid on top
        case cursorPlan, cursorOnDemand
        /// Per day with the Gemini CLI
        case geminiPro, geminiFlash
        /// The Antigravity CLI's windows
        case geminiFiveHour, geminiWeekly
        /// Per calendar month
        case copilotPremium, copilotChat

        var tool: Tool {
            switch self {
            case .cursorPlan, .cursorOnDemand: return .cursor
            case .geminiPro, .geminiFlash, .geminiFiveHour, .geminiWeekly: return .gemini
            case .copilotPremium, .copilotChat: return .copilot
            }
        }
    }

    var kind: Kind
    /// Used, 0 to 100
    var percentage: Double
    var resetsAt: Date?
    /// How long the whole window is, for the time marker. nil when the service does not say.
    var window: TimeInterval?

    var id: Kind { kind }
}

/// What one fetch brings
nonisolated struct ToolUsage: Codable, Equatable, Sendable {
    var limits: [ToolLimit]
    /// "Pro", "Business". nil when the service does not say.
    var plan: String?
    /// The email or user name the tool is signed in with
    var account: String?
}

nonisolated enum ToolError: Error, Equatable {
    /// No login of that tool on this Mac
    case notSignedIn
    /// There is one and it no longer works. The tool renews it when it is opened, we never do.
    case loginExpired
    case rateLimited
    case http(Int)
    /// An answer we cannot read
    case unreadable
}

/// Reads the login a tool has on this Mac, at the moment it is needed, or takes the one it is given, and asks the
/// tool's own service. It never stores, renews, changes or logs a token.
nonisolated protocol ToolClient: Sendable {
    /// Whether the tool is signed in here. Quick, silent (no Keychain prompt) and without the network.
    var isFound: Bool { get }
    func fetch() async throws -> ToolUsage
}

nonisolated enum ToolRequest {
    /// Nothing is kept on disk or shared with other sessions: the requests carry logins
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)

    /// A redirect to another host would take Cursor's cookie along, so none is followed
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    /// The body of a 200, a `ToolError` for everything else
    static func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return data
        case 401, 403: throw ToolError.loginExpired
        case 429: throw ToolError.rateLimited
        case let code: throw ToolError.http(code)
        }
    }

    /// With or without fractional seconds
    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
