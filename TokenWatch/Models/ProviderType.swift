//
//  ProviderType.swift
//  TokenWatch
//

import Foundation

enum ProviderType: String, Codable, CaseIterable, Hashable {
    case claude
    case codex

    var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        }
    }
}
