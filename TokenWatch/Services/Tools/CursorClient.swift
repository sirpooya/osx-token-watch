//
//  CursorClient.swift
//  TokenWatch
//

import Foundation
import SQLite3

/// Cursor's usage, with the login the Cursor app or the Cursor CLI has on this Mac.
nonisolated struct CursorClient: ToolClient {
    typealias Send = @Sendable (URLRequest) async throws -> Data

    private static let cliLogin = ForeignKeychainItem(service: "cursor-access-token", account: "cursor-user")

    /// Of a login made in the browser. Then nothing on this Mac is read.
    private let token: String?
    private let database: URL
    private let cliIsFound: @Sendable () -> Bool
    private let cliToken: @Sendable () -> String?
    private let send: Send

    init(
        token: String? = nil,
        home: URL = URL(fileURLWithPath: NSHomeDirectory()),
        cliIsFound: @escaping @Sendable () -> Bool = { Self.cliLogin.isReadable },
        cliToken: @escaping @Sendable () -> String? = { Self.cliLogin.secret() },
        send: @escaping Send = { try await ToolRequest.send($0) }
    ) {
        self.token = token
        database = home.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        self.cliIsFound = cliIsFound
        self.cliToken = cliToken
        self.send = send
    }

    var isFound: Bool { appLogin("1") != nil || cliIsFound() }

    func fetch() async throws -> ToolUsage {
        var error = ToolError.notSignedIn
        let given = token
        for read in given == nil ? [appToken, cliToken] : [{ given }] {
            // Off the caller's actor: this waits for a file or for another program
            guard let token = await Task.detached(operation: { read() }).value else { continue }
            error = .loginExpired
            guard let cookie = Self.cookie(for: token) else { continue }
            do {
                return try await usage(cookie: cookie)
            } catch ToolError.loginExpired {
                continue
            }
        }
        throw error
    }

    // MARK: - Requests

    private func usage(cookie: String) async throws -> ToolUsage {
        async let account = email(cookie: cookie)
        var usage = try Self.parse(await get("usage-summary", cookie: cookie))
        usage.account = await account
        return usage
    }

    /// Only a label, so the usage is shown without it too
    private func email(cookie: String) async -> String? {
        struct Me: Decodable { let email: String? }
        guard let data = try? await get("auth/me", cookie: cookie),
              let email = try? JSONDecoder().decode(Me.self, from: data).email, !email.isEmpty else { return nil }
        return email
    }

    private func get(_ path: String, cookie: String) async throws -> Data {
        var request = URLRequest(url: URL(string: "https://cursor.com/api/\(path)")!)
        // Otherwise a cookie from an earlier answer replaces ours
        request.httpShouldHandleCookies = false
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await send(request)
    }

    /// The website's own session cookie: the user id, "::" and the token. nil when the token has run out or is not one.
    static func cookie(for token: String, now: Date = Date()) -> String? {
        struct Payload: Decodable { let sub: String; let exp: Double }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.exp > now.timeIntervalSince1970 + 60,
              // "google-oauth2|user_01ABC"
              let user = payload.sub.split(separator: "|").last,
              // Nothing that could end the header or add a second cookie
              (user + token).utf8.allSatisfy({ isalnum(Int32($0)) != 0 || "._-".utf8.contains($0) })
        else { return nil }
        return "WorkosCursorSessionToken=\(user)%3A%3A\(token)"
    }

    // MARK: - The answer

    private struct Summary: Decodable {
        /// Money in cents
        struct Budget: Decodable {
            let enabled: Bool?
            let used: Double?
            let limit: Double?
            let totalPercentUsed: Double?

            var percentage: Double? {
                guard let limit, limit > 0 else { return nil }
                return (used ?? 0) / limit * 100
            }
        }
        /// A company member can have `overall` (their own cap) in place of `plan`
        struct Individual: Decodable { let plan, overall, onDemand: Budget? }
        /// `pooled` is what the whole team shares
        struct Team: Decodable { let pooled, onDemand: Budget? }

        let billingCycleStart, billingCycleEnd, membershipType: String?
        let isUnlimited: Bool?
        let individualUsage: Individual?
        let teamUsage: Team?
    }

    static func parse(_ data: Data) throws -> ToolUsage {
        guard let summary = try? JSONDecoder().decode(Summary.self, from: data) else { throw ToolError.unreadable }
        let own = summary.individualUsage, team = summary.teamUsage

        // Cursor's own percentage first. It is what its dashboard shows, and it is not used / limit: 86 of 2000 cents
        // was 0.44 % there, because the limit leaves out what Cursor adds for free.
        var plan = own?.plan?.totalPercentUsed ?? own?.plan?.percentage
        // Without limits there is nothing to fill, and a bar that stays at 0 % says nothing
        if summary.isUnlimited == true, own?.plan?.percentage == nil { plan = nil }
        plan = plan ?? own?.overall?.percentage ?? team?.pooled?.percentage

        // Without a limit of their own, what stops a member is the limit of the team
        let onDemand = own?.onDemand?.enabled == false
            ? nil
            : [own?.onDemand, team?.onDemand].compactMap { $0?.enabled == false ? nil : $0?.percentage }.first

        guard summary.membershipType != nil || plan != nil || onDemand != nil else { throw ToolError.unreadable }

        let end = ToolRequest.date(summary.billingCycleEnd)
        let window = ToolRequest.date(summary.billingCycleStart).flatMap { start in end?.timeIntervalSince(start) }
        func limit(_ kind: ToolLimit.Kind, _ percentage: Double?) -> ToolLimit? {
            percentage.map {
                ToolLimit(kind: kind, percentage: min(max($0, 0), 100), resetsAt: end,
                          window: window.flatMap { $0 > 0 ? $0 : nil })
            }
        }
        return ToolUsage(
            limits: [limit(.cursorPlan, plan), limit(.cursorOnDemand, onDemand)].compactMap { $0 },
            // "pro_plus"
            plan: summary.membershipType?.split(separator: "_").map(\.capitalized).joined(separator: " "),
            account: nil
        )
    }

    // MARK: - The app's login

    private func appToken() -> String? {
        guard let data = appLogin("value") else { return nil }
        // UTF-16 in some versions, which has a zero after every letter
        return String(data: data, encoding: data.contains(0) ? .utf16LittleEndian : .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One column of the row with the app's token. Newer versions of Cursor encrypt the token with a key in the
    /// Keychain, and reading that key asks for the password, so such a login counts as not there.
    private func appLogin(_ column: String) -> Data? {
        let sql = """
            SELECT \(column) FROM ItemTable WHERE key = 'cursorAuth/accessToken' AND length(value) > 0
            AND CAST(value AS TEXT) NOT LIKE 'cursor-safe-storage:%'
            """
        // A database in WAL mode cannot be opened read-only once Cursor has quit and taken its -wal file along.
        // `immutable` can, but it ignores that file, so it is only for when there is none.
        for mode in ["mode=ro", "immutable=1"] {
            if mode == "immutable=1", FileManager.default.fileExists(atPath: database.path + "-wal") { return nil }
            var db: OpaquePointer?
            var row: OpaquePointer?
            defer {
                sqlite3_finalize(row)
                sqlite3_close(db)
            }
            guard sqlite3_open_v2(database.absoluteString + "?" + mode, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
                  sqlite3_busy_timeout(db, 250) == SQLITE_OK,
                  sqlite3_prepare_v2(db, sql, -1, &row, nil) == SQLITE_OK else { continue }
            switch sqlite3_step(row) {
            case SQLITE_ROW:
                return sqlite3_column_blob(row, 0).map { Data(bytes: $0, count: Int(sqlite3_column_bytes(row, 0))) }
            case SQLITE_DONE:
                return nil
            default:
                continue
            }
        }
        return nil
    }
}
