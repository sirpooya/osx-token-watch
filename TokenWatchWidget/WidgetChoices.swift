//
//  WidgetChoices.swift
//  TokenWatchWidget
//
//  What can be chosen under Edit Widget, and the buttons in a widget.
//

import AppIntents
import WidgetKit

// MARK: - A Limit

struct LimitChoice: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Limit")
    static let defaultQuery = LimitQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct LimitQuery: EntityQuery {
    private var all: [LimitChoice] {
        (WidgetSnapshot.load()?.limits ?? []).map { LimitChoice(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [LimitChoice] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [LimitChoice] { all }
    func defaultResult() async -> LimitChoice? { all.first }
}

struct ChooseLimit: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Limit"

    @Parameter(title: "Limit") var limit: LimitChoice?
}

/// The same without extra usage, which has no window and so no pace
struct PacedLimitQuery: EntityQuery {
    private var all: [PacedLimitChoice] {
        (WidgetSnapshot.load()?.limits ?? []).filter { $0.window != nil }.map { PacedLimitChoice(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [PacedLimitChoice] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [PacedLimitChoice] { all }
    func defaultResult() async -> PacedLimitChoice? { all.first }
}

struct PacedLimitChoice: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Limit")
    static let defaultQuery = PacedLimitQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ChoosePacedLimit: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Limit"

    @Parameter(title: "Limit") var limit: PacedLimitChoice?
}

// MARK: - An Account

struct AccountChoice: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Account")
    static let defaultQuery = AccountQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

/// Without a default: nothing chosen means all of them, or the first where only one fits
struct AccountQuery: EntityQuery {
    private var all: [AccountChoice] {
        (WidgetSnapshot.load()?.accounts ?? []).map { AccountChoice(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [AccountChoice] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [AccountChoice] { all }
}

struct ChooseAccount: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Account"

    @Parameter(title: "Account") var account: AccountChoice?
}

// MARK: - A Provider and a Figure

enum ProviderChoice: String, AppEnum {
    case all, claude, codex

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Provider")
    static let caseDisplayRepresentations: [ProviderChoice: DisplayRepresentation] = [
        .all: "All", .claude: "Claude", .codex: "Codex"
    ]

    /// nil for both together
    var provider: String? { self == .all ? nil : rawValue }
}

enum FigureChoice: String, AppEnum {
    case today, days30, credits

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Figure")
    static let caseDisplayRepresentations: [FigureChoice: DisplayRepresentation] = [
        .today: "Today", .days30: "30 Days", .credits: "Credits Left"
    ]
}

struct ChooseProvider: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Provider"

    @Parameter(title: "Provider", default: .all) var provider: ProviderChoice
}

struct ChooseFigure: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Cost"

    @Parameter(title: "Figure", default: .today) var figure: FigureChoice
    @Parameter(title: "Provider", default: .all) var provider: ProviderChoice
}

// MARK: - The Switcher's Buttons

/// Runs in the widget itself, which macOS then draws again
struct SwitchAccount: AppIntent {
    static let title: LocalizedStringResource = "Switch Account"
    static let isDiscoverable = false

    private static let key = "switcher.account"
    static var selected: String? { UserDefaults.standard.string(forKey: key) }

    @Parameter(title: "Account") var account: String

    init() {}
    init(account: String) { self.account = account }

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(account, forKey: Self.key)
        return .result()
    }
}
