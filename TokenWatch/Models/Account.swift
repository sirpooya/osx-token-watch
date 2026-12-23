//
//  Account.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-02-05.
//

import Foundation

/// Credential source
/// Decides where the token comes from on a refresh: manually pasted credentials and browser OAuth credentials live on the account,
/// while a CLI synced account re-reads Claude Code's Keychain entry on every poll (the CLI rotates it behind our back).
enum CredentialSource: String, Codable {
    /// A manually pasted sessionKey, or a refresh_token the app got through browser OAuth itself
    case manual
    /// Synced from Claude Code CLI's Keychain entry
    case claudeCodeCLI

    var isCLISynced: Bool { self == .claudeCodeCLI }
}

struct Account: Codable, Identifiable, Equatable {
    let id: UUID
    var sessionKey: String
    var organizationId: String
    var organizationName: String
    var alias: String?
    let createdAt: Date
    var provider: ProviderType
    /// Credential source (absent in older data, which decodes as .manual)
    var credentialSource: CredentialSource
    /// Keychain service name for a CLI synced account (nil for every other source)
    var keychainService: String?
    /// ChatGPT workspace a Codex login belongs to. A personal and a team account can share one email,
    /// and only this tells them apart. nil until the first fetch for accounts stored before it existed.
    var workspaceId: String?

    var displayName: String {
        if let alias = alias, !alias.isEmpty {
            return alias
        }
        return organizationName
    }

    /// An OAuth account (the sk-ant-ort01- prefix) is usable on its refresh_token alone; a session
    /// cookie account needs its organization too. Codex needs only its credential.
    var hasUsableCredential: Bool {
        guard !sessionKey.isEmpty else { return false }
        return provider == .codex || sessionKey.hasPrefix("sk-ant-ort01-") || !organizationId.isEmpty
    }

    /// What history is filed under. Not the id: logging out and in again makes a new one.
    var historyKey: String { "\(organizationId)/\(organizationName.lowercased())" }

    /// Whether two entries are the same login. The organization alone is not enough: everyone on a
    /// Team plan shares one, so two colleagues' accounts would replace each other. When both names are
    /// emails they decide; an older cookie account is named after its organization and still matches.
    func isSameLogin(as other: Account) -> Bool {
        guard organizationId.lowercased() == other.organizationId.lowercased() else { return false }
        if let workspaceId, let otherWorkspace = other.workspaceId, workspaceId != otherWorkspace { return false }
        guard organizationName.contains("@"), other.organizationName.contains("@") else { return true }
        return organizationName.lowercased() == other.organizationName.lowercased()
    }

    // MARK: - CodingKeys

    private enum CodingKeys: String, CodingKey {
        case id, sessionKey, organizationId, organizationName, alias, createdAt, provider
        case credentialSource, keychainService, workspaceId
    }

    // MARK: - Codable

    // Custom decoding: older JSON has no provider field and defaults to .claude, so stored accounts need zero migration
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        sessionKey = try container.decode(String.self, forKey: .sessionKey)
        organizationId = try container.decode(String.self, forKey: .organizationId)
        organizationName = try container.decode(String.self, forKey: .organizationName)
        alias = try container.decodeIfPresent(String.self, forKey: .alias)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        provider = try container.decodeIfPresent(ProviderType.self, forKey: .provider) ?? .claude
        credentialSource = try container.decodeIfPresent(CredentialSource.self, forKey: .credentialSource) ?? .manual
        keychainService = try container.decodeIfPresent(String.self, forKey: .keychainService)
        workspaceId = try container.decodeIfPresent(String.self, forKey: .workspaceId)
    }

    // MARK: - Initialization

    init(
        sessionKey: String,
        organizationId: String,
        organizationName: String,
        alias: String? = nil,
        provider: ProviderType = .claude,
        credentialSource: CredentialSource = .manual,
        keychainService: String? = nil,
        workspaceId: String? = nil
    ) {
        self.workspaceId = workspaceId
        self.id = UUID()
        self.sessionKey = sessionKey
        self.organizationId = organizationId
        self.organizationName = organizationName
        self.alias = alias
        self.createdAt = Date()
        self.provider = provider
        self.credentialSource = credentialSource
        self.keychainService = keychainService
    }

    init(
        id: UUID,
        sessionKey: String,
        organizationId: String,
        organizationName: String,
        alias: String?,
        createdAt: Date,
        provider: ProviderType = .claude,
        credentialSource: CredentialSource = .manual,
        keychainService: String? = nil
    ) {
        self.id = id
        self.sessionKey = sessionKey
        self.organizationId = organizationId
        self.organizationName = organizationName
        self.alias = alias
        self.createdAt = createdAt
        self.provider = provider
        self.credentialSource = credentialSource
        self.keychainService = keychainService
    }

    // MARK: - Equatable

    static func == (lhs: Account, rhs: Account) -> Bool {
        return lhs.id == rhs.id
    }
}
