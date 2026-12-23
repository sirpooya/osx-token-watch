//
//  ServiceStatus.swift
//  TokenWatch
//

import Foundation

/// A problem that Claude or OpenAI reports on its own public status page
nonisolated struct ServiceStatus: Equatable, Sendable {
    enum Level: Int, Sendable {
        case slow = 1, down
    }

    let level: Level
    /// The part that has the problem, by the page's own name ("Claude Code"). Not translated.
    let service: String
    let since: Date?
}

/// Reads the two status pages. nil means that everything we depend on works.
nonisolated enum ServiceStatusPage {
    // MARK: - Claude

    static let claudeURL = URL(string: "https://status.claude.com/api/v2/summary.json")!

    /// What the user depends on, the one to name first when both are affected
    private static let claudeParts = ["Claude Code", "Claude API"]

    static func claude(_ data: Data) throws -> ServiceStatus? {
        struct Page: Decodable {
            let components: [Component]
            let incidents: [Incident]?
        }
        struct Component: Decodable {
            let name: String
            let status: String
        }
        struct Incident: Decodable {
            let started_at: String?
            let created_at: String?
            let components: [Component]?
        }

        let page = try JSONDecoder().decode(Page.self, from: data)
        let affected = claudeParts.compactMap { part -> (part: String, name: String, level: ServiceStatus.Level)? in
            // "Claude API (api.anthropic.com)"
            guard let component = page.components.first(where: { $0.name == part || $0.name.hasPrefix(part + " (") }),
                  let level = level(component.status) else { return nil }
            return (part, component.name, level)
        }
        guard let worst = worst(affected, by: \.level) else { return nil }
        let since = (page.incidents ?? [])
            .filter { ($0.components ?? []).contains { $0.name == worst.name } }
            .compactMap { date($0.started_at ?? $0.created_at) }
            .min()
        return ServiceStatus(level: worst.level, service: worst.part, since: since)
    }

    // MARK: - Codex

    /// The page's own data. OpenAI's `summary.json` lists parts of every product under names like "CLI",
    /// without saying which product they belong to.
    static let codexURL = URL(string: "https://status.openai.com/proxy/status.openai.com")!

    static func codex(_ data: Data) throws -> ServiceStatus? {
        struct Page: Decodable { let summary: Summary }
        struct Summary: Decodable {
            let structure: Structure
            let affected_components: [Affected]?
            let ongoing_incidents: [Incident]?
        }
        struct Structure: Decodable { let items: [Item] }
        struct Item: Decodable { let group: Group? }
        struct Group: Decodable {
            let name: String
            let components: [Part]?
        }
        struct Part: Decodable {
            let component_id: String
            let name: String
        }
        struct Affected: Decodable {
            let component_id: String
            let status: String
        }
        struct Incident: Decodable {
            let published_at: String?
            let created_at: String?
            let affected_components: [Affected]?
        }

        let summary = try JSONDecoder().decode(Page.self, from: data).summary
        // "Codex on Web" has nothing to do with the limits or the tools on this Mac
        let ids = Set(summary.structure.items.compactMap(\.group).filter { $0.name == "Codex" }
            .flatMap { $0.components ?? [] }
            .filter { !$0.name.contains("Web") }
            .map(\.component_id))
        let levels = (summary.affected_components ?? []).filter { ids.contains($0.component_id) }.compactMap { level($0.status) }
        guard let worst = worst(levels, by: \.self) else { return nil }
        let since = (summary.ongoing_incidents ?? [])
            .filter { ($0.affected_components ?? []).contains { ids.contains($0.component_id) } }
            .compactMap { date($0.published_at ?? $0.created_at) }
            .min()
        return ServiceStatus(level: worst, service: "Codex", since: since)
    }

    // MARK: - Shared

    private static func level(_ status: String) -> ServiceStatus.Level? {
        switch status {
        case "operational": return nil
        case "partial_outage", "major_outage", "full_outage": return .down
        // degraded_performance, under_maintenance, and whatever they add next
        default: return .slow
        }
    }

    /// The first of the worst, so the order of the list decides between two that are equally bad
    private static func worst<T>(_ items: [T], by level: KeyPath<T, ServiceStatus.Level>) -> T? {
        items.first { $0[keyPath: level] == .down } ?? items.first
    }

    private static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: text)
    }
}
