//
//  UserSettings.swift
//  TokenWatch
//

import Foundation
import SwiftUI
import Combine
import ServiceManagement
import OSLog

// MARK: - Display Modes

/// Menu bar icon display mode
enum IconDisplayMode: String, CaseIterable, Codable {
    /// Percentage ring only
    case percentageOnly = "percentage_only"
    /// App icon only
    case iconOnly = "icon_only"
    /// Both the icon and the percentage
    case both = "both"
    /// No icon (a pointed separator in dual provider mode)
    case none = "no_display"

    var localizedName: String {
        switch self {
        case .percentageOnly:
            return L.Display.percentageOnly
        case .iconOnly:
            return L.Display.iconOnly
        case .both:
            return L.Display.both
        case .none:
            return L.Display.none
        }
    }
}

/// Menu bar icon style mode
enum IconStyleMode: String, CaseIterable, Codable {
    /// Colored and translucent (default, color with no background)
    case colorTranslucent = "color_translucent"
    /// Colored with a background
    case colorWithBackground = "color_with_background"
    /// Monochrome (template mode, follows the system theme)
    case monochrome = "monochrome"
    
    var localizedName: String {
        switch self {
        case .colorTranslucent:
            return L.IconStyle.colorTranslucent
        case .colorWithBackground:
            return L.IconStyle.colorWithBackground
        case .monochrome:
            return L.IconStyle.monochrome
        }
    }
    
    var description: String {
        switch self {
        case .colorTranslucent:
            return L.IconStyle.colorTranslucentDesc
        case .colorWithBackground:
            return L.IconStyle.colorWithBackgroundDesc
        case .monochrome:
            return L.IconStyle.monochromeDesc
        }
    }
}

// MARK: - Refresh Modes

/// Refresh mode
enum RefreshMode: String, CaseIterable, Codable {
    /// Shown as "Adaptive": adjusts to usage and to Claude Code or Codex being used on this Mac
    case smart = "smart"
    /// Fixed interval (set by the user)
    case fixed = "fixed"
    /// Only when the user refreshes or opens the popover
    case manual = "manual"

    var localizedName: String {
        switch self {
        case .smart:
            return L.Refresh.smartMode
        case .fixed:
            return L.Refresh.fixedMode
        case .manual:
            return L.Refresh.manual
        }
    }
}

/// Data refresh interval
enum RefreshInterval: Int, CaseIterable, Codable {
    /// Refresh once a minute
    case oneMinute = 60
    /// Refresh every 3 minutes
    case threeMinutes = 180
    /// Refresh every 5 minutes
    case fiveMinutes = 300
    /// Refresh every 10 minutes
    case tenMinutes = 600
    case fifteenMinutes = 900
    case thirtyMinutes = 1800

    var localizedName: String { L.Refresh.minutes(rawValue / 60) }
}

// MARK: - Limit Types

/// Limit type
enum LimitType: String, CaseIterable, Codable {
    /// 5 hour limit
    case fiveHour = "five_hour"
    /// 7 day limit
    case sevenDay = "seven_day"
    /// Extra Usage, the extra paid allowance
    case extraUsage = "extra_usage"
    /// Opus weekly limit
    case opusWeekly = "seven_day_opus"
    /// Sonnet weekly limit
    case sonnetWeekly = "seven_day_sonnet"
    /// Codex 5 hour window (primary)
    case codexPrimary = "codex_primary"
    /// Codex 7 day window (secondary)
    case codexSecondary = "codex_secondary"
    /// Codex Extra Usage / credits
    case codexExtraUsage = "codex_extra_usage"

    /// Owning provider
    var provider: ProviderType {
        switch self {
        case .fiveHour, .sevenDay, .extraUsage, .opusWeekly, .sonnetWeekly:
            return .claude
        case .codexPrimary, .codexSecondary, .codexExtraUsage:
            return .codex
        }
    }

    /// Whether the icon is a circle (5 hour, 7 day and both Codex entries)
    var isCircular: Bool {
        return self == .fiveHour || self == .sevenDay || self == .codexPrimary || self == .codexSecondary
    }

    /// Whether the icon is a rectangle (Opus and Sonnet)
    var isRectangular: Bool {
        return self == .opusWeekly || self == .sonnetWeekly
    }

    /// Whether the icon is a hexagon (Extra Usage)
    var isHexagonal: Bool {
        return self == .extraUsage || self == .codexExtraUsage
    }

    /// Whether it uses a dashed style (the 7 day type)
    var usesDashedStyle: Bool {
        return self == .sevenDay || self == .codexSecondary
    }

    /// Display name
    var displayName: String {
        switch self {
        case .fiveHour:
            return L.LimitTypes.fiveHour
        case .sevenDay:
            return L.LimitTypes.sevenDay
        case .opusWeekly:
            return L.LimitTypes.opusWeekly
        case .sonnetWeekly:
            return L.LimitTypes.sonnetWeekly
        case .extraUsage:
            return L.LimitTypes.extraUsage
        case .codexPrimary:
            return L.LimitTypes.codexPrimary
        case .codexSecondary:
            return L.LimitTypes.codexSecondary
        case .codexExtraUsage:
            return L.LimitTypes.codexExtraUsage
        }
    }

    /// Name for a list already grouped under a provider heading, so Codex rows drop the
    /// "Codex" prefix the heading already says. Reuses the Claude labels, which is what the
    /// popover shows for the same Codex rows. Notifications keep `displayName`.
    var groupedName: String {
        switch self {
        case .codexPrimary:
            return LimitType.fiveHour.displayName
        case .codexSecondary:
            return LimitType.sevenDay.displayName
        case .extraUsage, .codexExtraUsage:
            // The popover's label: the full one is too long for this list in French
            return L.DetailRow.extraUsage
        default:
            return displayName
        }
    }
}

// MARK: - Limit List Style

/// How the details panel lists the limits
enum LimitListStyle: String, CaseIterable {
    /// Name and time over the bar, the percentage at the end
    case standard
    /// One line per limit
    case compact
    /// A card per service, with the used figure, the reset and the outlook around every bar
    case detailed
}

// MARK: - Display Mode

/// Display mode (smart or custom)
enum DisplayMode: String, CaseIterable, Codable {
    /// Smart display, shows every limit type that has data
    case smart = "smart"
    /// Custom display, the user picks which limit types to show
    case custom = "custom"

    var localizedName: String {
        switch self {
        case .smart:
            return L.DisplayOptions.smartDisplay
        case .custom:
            return L.DisplayOptions.customDisplay
        }
    }
}

/// Time format preference
enum TimeFormatPreference: String, CaseIterable, Codable {
    /// Follow the system
    case system = "system"
    /// 12 hour clock
    case twelveHour = "twelve_hour"
    /// 24 hour clock
    case twentyFourHour = "twenty_four_hour"

    var localizedName: String {
        switch self {
        case .system:
            return L.TimeFormat.system
        case .twelveHour:
            return L.TimeFormat.twelveHour
        case .twentyFourHour:
            return L.TimeFormat.twentyFourHour
        }
    }
}

/// App appearance mode
enum AppAppearance: String, CaseIterable, Codable {
    /// Follow the system
    case system = "system"
    /// Light
    case light = "light"
    /// Dark
    case dark = "dark"

    var localizedName: String {
        switch self {
        case .system:
            return L.Appearance.system
        case .light:
            return L.Appearance.light
        case .dark:
            return L.Appearance.dark
        }
    }

    /// The matching SwiftUI ColorScheme (system returns nil, meaning follow the system)
    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

/// App language options
enum AppLanguage: String, CaseIterable, Codable {
    /// English
    case english = "en"
    /// Japanese
    case japanese = "ja"
    /// Simplified Chinese
    case chinese = "zh-Hans"
    /// Traditional Chinese
    case chineseTraditional = "zh-Hant"
    /// Korean
    case korean = "ko"
    /// French
    case french = "fr"
    /// German
    case german = "de"

    var localizedName: String {
        switch self {
        case .english:
            return L.Language.english
        case .japanese:
            return L.Language.japanese
        case .chinese:
            return L.Language.chinese
        case .chineseTraditional:
            return L.Language.chineseTraditional
        case .korean:
            return L.Language.korean
        case .french:
            return L.Language.french
        case .german:
            return L.Language.german
        }
    }
}

extension AppLanguage {
    /// Convert the app language to its Locale
    var locale: Locale {
        switch self {
        case .english:
            return Locale(identifier: "en_US")
        case .japanese:
            return Locale(identifier: "ja_JP")
        case .chinese:
            return Locale(identifier: "zh_CN")
        case .chineseTraditional:
            return Locale(identifier: "zh_TW")
        case .korean:
            return Locale(identifier: "ko_KR")
        case .french:
            return Locale(identifier: "fr_FR")
        case .german:
            return Locale(identifier: "de_DE")
        }
    }
}

// MARK: - User Settings

/// User settings
/// Owns every user setting: authentication, display options, language and the rest
/// Sensitive data (organization ID and session key) is stored in the Keychain
/// Non sensitive settings are stored in UserDefaults
class UserSettings: ObservableObject {
    // MARK: - Singleton

    /// Shared instance
    static let shared = UserSettings()

    /// Default value for customDisplayTypes, shared by init() and resetToDefaults() so the two cannot drift apart
    static let defaultCustomDisplayTypes: Set<LimitType> = [.fiveHour, .sevenDay]

    // MARK: - Properties

    private let defaults = UserDefaults.standard
    private let keychain = KeychainManager.shared

    /// Combine subscriptions: forwards accountStore's objectWillChange, so SwiftUI views bound to UserSettings
    /// also update when account data changes (see the subscription in init())
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Multi account support (v2.1.0, split into AccountStore, see audit report 4.1)

    /// Account CRUD, persistence and the current account ID all moved to AccountStore, so this is only a facade
    /// that forwards, keeping every call site (settings.accounts, settings.addAccount(...) and so on) unchanged.
    let accountStore = AccountStore()

    var accounts: [Account] { accountStore.accounts }
    var currentAccountId: UUID? { accountStore.currentAccountId }
    var currentAccount: Account? { accountStore.currentAccount }

    var sessionKey: String {
        get { accountStore.sessionKey }
        set { accountStore.sessionKey = newValue }
    }

    var organizationId: String {
        get { accountStore.organizationId }
        set { accountStore.organizationId = newValue }
    }

    /// Semantic alias for the Claude account list (same as accounts, keeps provider aware code symmetric)
    var claudeAccounts: [Account] { accountStore.claudeAccounts }

    // MARK: - Codex account support

    var codexAccounts: [Account] { accountStore.codexAccounts }
    var currentCodexAccountId: UUID? { accountStore.currentCodexAccountId }
    var currentCodexAccount: Account? { accountStore.currentCodexAccount }
    var codexSessionToken: String { accountStore.codexSessionToken }
    /// Signed in to Codex, and it is not switched off
    var hasValidCodexCredentials: Bool { !isSwitchedOff(.codex) && accountStore.hasValidCodexCredentials }

    /// Whether both a Claude and a Codex account exist (which puts the UI into multi provider form)
    var isMultiProviderActive: Bool {
        if isSwitchedOff(.claude) || isSwitchedOff(.codex) { return false }
        #if DEBUG
        if debugModeEnabled {
            return !hasNothingTicked(for: .claude) && !hasNothingTicked(for: .codex)
        }
        #endif
        return !accounts.isEmpty && !codexAccounts.isEmpty
    }

    // MARK: - Switching a provider off

    /// Claude or Codex switched off on its page in the Accounts tab: still signed in, but not fetched and not
    /// shown anywhere. `ToolsStore.tracked` is the same for the other tools.
    @Published private var switchedOff: Set<ProviderType> = Set(
        (UserDefaults.standard.stringArray(forKey: "providers.switchedOff") ?? []).compactMap(ProviderType.init)
    ) {
        didSet { defaults.set(switchedOff.map(\.rawValue).sorted(), forKey: "providers.switchedOff") }
    }

    func isSwitchedOff(_ provider: ProviderType) -> Bool { switchedOff.contains(provider) }

    var shownClaudeAccounts: [Account] { isSwitchedOff(.claude) ? [] : accounts }
    var shownCodexAccounts: [Account] { isSwitchedOff(.codex) ? [] : codexAccounts }

    /// The last one on cannot be switched off: the panel would ask to sign in although you are
    func canSwitchOff(_ provider: ProviderType) -> Bool {
        let others = provider == .claude ? shownCodexAccounts : shownClaudeAccounts
        return !others.isEmpty || !ToolsStore.shared.tracked.isEmpty
    }

    func setSwitchedOff(_ provider: ProviderType, _ isOff: Bool) {
        guard isOff != isSwitchedOff(provider), !isOff || canSwitchOff(provider) else { return }
        if isOff { switchedOff.insert(provider) } else { switchedOff.remove(provider) }
        // The other accounts of this provider follow the account list
        accountStore.objectWillChange.send()
        NotificationCenter.default.post(name: .accountChanged, object: nil, userInfo: [Notification.UserInfoKey.provider: provider.rawValue])
    }

    /// Call after something else was switched off or logged out. With nothing left on, what is still signed in comes back.
    func keepSomethingOn() {
        guard shownClaudeAccounts.isEmpty, shownCodexAccounts.isEmpty, ToolsStore.shared.tracked.isEmpty else { return }
        switchedOff.forEach { setSwitchedOff($0, false) }
    }

    /// The order of the Accounts list, which the panel, the menu bar and the widgets follow. As ids, and only
    /// once something was dragged: `providerOrder` puts whatever is missing at the end.
    @Published private var savedOrder: [String] = UserDefaults.standard.stringArray(forKey: "providers.order") ?? [] {
        didSet {
            defaults.set(savedOrder, forKey: "providers.order")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    var providerOrder: [ProviderPage] {
        let saved = savedOrder.compactMap { id in ProviderPage.all.first { $0.id == id } }
        return saved + ProviderPage.all.filter { !saved.contains($0) }
    }

    /// - Parameter active: the ones that are on, in their new order. The others follow them.
    func setProviderOrder(active: [ProviderPage]) {
        savedOrder = (active + providerOrder.filter { !active.contains($0) }).map(\.id)
    }

    /// Codex was dragged above Claude
    var isCodexFirst: Bool {
        providerOrder.first { $0.type != nil } == .codex
    }

    // MARK: - Non sensitive settings (stored in UserDefaults)

    /// Menu bar icon display mode
    @Published var iconDisplayMode: IconDisplayMode {
        didSet {
            defaults.set(iconDisplayMode.rawValue, forKey: "iconDisplayMode")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }
    
    /// Menu bar icon style mode
    @Published var iconStyleMode: IconStyleMode {
        didSet {
            defaults.set(iconStyleMode.rawValue, forKey: "iconStyleMode")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// What each account's plan is, cached for the popover title ("Claude Team Premium", "Codex Plus").
    /// Cached rather than fetched on demand: the only free sources are read on a background queue, and
    /// the header cannot touch the Keychain while rendering. Per account, since several can be on show.
    struct AccountPlan: Codable, Equatable {
        /// "team" from Claude Code's Keychain entry, "claude_team" from the profile, or Codex's `plan_type`
        var tier = ""
        /// Claude's rate limit tier, e.g. "default_claude_max_5x". It is what actually sizes the
        /// limits, so it tells a Team Premium seat from a Standard one.
        var rateLimitTier = ""
        /// Codex's own name for the plan ("Business Premium"), which carries the seat type
        var displayName = ""
        /// The team's own name, nil until asked. Optional so plans saved before it existed still decode.
        var team: String?
    }

    @Published private(set) var accountPlans: [String: AccountPlan] {
        didSet {
            guard accountPlans != oldValue, let data = try? JSONEncoder().encode(accountPlans) else { return }
            defaults.set(data, forKey: "account.plans")
        }
    }

    /// Accounts whose login stopped working, so only signing in again helps. Kept in memory: the next
    /// fetch finds out again.
    #if DEBUG
    @Published private(set) var deadLogins = Set(UserDefaults.standard.stringArray(forKey: "debugDeadLogins") ?? [])
    #else
    @Published private(set) var deadLogins: Set<String> = []
    #endif

    func noteLogin(of id: UUID?, isDead: Bool) {
        guard let id = id?.uuidString, deadLogins.contains(id) != isDead else { return }
        if isDead { deadLogins.insert(id) } else { deadLogins.remove(id) }
    }

    func needsSignIn(_ account: Account) -> Bool { deadLogins.contains(account.id.uuidString) }

    /// Record what a fetch learned about an account's plan. Empty values never erase a known one.
    func recordPlan(for id: UUID?, tier: String = "", rateLimitTier: String = "", displayName: String = "", team: String = "") {
        guard let id else { return }
        var plan = accountPlans[id.uuidString] ?? AccountPlan()
        if !tier.isEmpty { plan.tier = tier }
        if !rateLimitTier.isEmpty { plan.rateLimitTier = rateLimitTier }
        if !displayName.isEmpty { plan.displayName = displayName }
        if !team.isEmpty { plan.team = team }
        if plan != accountPlans[id.uuidString] { accountPlans[id.uuidString] = plan }
    }

    /// The plan as it reads next to the provider's name. Empty when unknown or not worth a badge.
    /// Normalized generically rather than matched against a fixed list, so a plan this build has never
    /// heard of still prints instead of vanishing.
    func planLabel(for account: Account?) -> String {
        guard let account, let plan = accountPlans[account.id.uuidString] else { return "" }
        if account.provider == .codex {
            let display = plan.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !display.isEmpty { return display }
            // The API's internal SKU names carry billing qualifiers the user never sees on
            // chatgpt.com, e.g. "self_serve_business_prolite" is just the Business plan
            let tier = plan.tier.lowercased()
                .replacingOccurrences(of: "self_serve_", with: "")
                .replacingOccurrences(of: "_prolite", with: "")
            return Self.planLabel(tier, dropPrefix: "chatgpt_")
        }
        let name = Self.planLabel(plan.tier, dropPrefix: "claude_")
        guard !name.isEmpty, let seat = Self.seatLabel(plan: name, rateLimitTier: plan.rateLimitTier) else {
            return name
        }
        return "\(name) \(seat)"
    }

    /// The name of the team an account belongs to, empty on a personal plan: there the organization is
    /// only the person again ("ana@example.com's Organization").
    func teamName(for account: Account) -> String {
        guard isTeamPlan(account.id), let team = accountPlans[account.id.uuidString]?.team, !team.contains("@") else { return "" }
        return team
    }

    /// A team account whose team name has not been fetched yet
    func needsTeamName(_ id: UUID) -> Bool {
        isTeamPlan(id) && accountPlans[id.uuidString]?.team == nil
    }

    private func isTeamPlan(_ id: UUID) -> Bool {
        guard let plan = accountPlans[id.uuidString] else { return false }
        let names = "\(plan.tier) \(plan.displayName)".lowercased()
        return ["team", "business", "enterprise", "edu"].contains { names.contains($0) }
    }

    /// "Team Premium · Acme", as the account list shows it
    func planAndTeam(for account: Account) -> String {
        [planLabelInList(for: account), teamName(for: account)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The current accounts' plans, for places that name one plan per provider
    var claudeSubscriptionTierLabel: String { planLabel(for: currentAccount) }
    var codexPlanLabel: String { planLabel(for: currentCodexAccount) }

    /// The same for the account list, where a free account says so: next to a team account on the same
    /// email, a missing plan would leave two rows that look alike.
    func planLabelInList(for account: Account) -> String {
        let label = planLabel(for: account)
        guard label.isEmpty, let tier = accountPlans[account.id.uuidString]?.tier.lowercased(),
              tier == "free" || tier.hasSuffix("_free") else { return label }
        return "Free"
    }

    /// The seat or usage multiplier that follows the plan name: "Team Premium", "Max 20x".
    /// nil when the tier is unknown or adds nothing (Pro has one size).
    /// Team and Enterprise seats on a Max rate limit tier are Premium seats, anything else is Standard.
    private static func seatLabel(plan: String, rateLimitTier: String) -> String? {
        let tier = rateLimitTier.lowercased()
        guard !tier.isEmpty else { return nil }
        let multiplier = tier.range(of: #"max_(\d+)x"#, options: .regularExpression)
            .map { tier[$0].dropFirst(4) }   // "5x" / "20x"
        switch plan.lowercased() {
        case "team", "enterprise":
            return multiplier == nil ? "Standard" : "Premium"
        case "max":
            return multiplier.map(String.init)
        default:
            return nil
        }
    }

    /// Shared plan name formatting: lowercase, drop a provider prefix, title case each word.
    /// Empty for plans not worth a badge (free, none, unknown).
    private static func planLabel(_ raw: String, dropPrefix prefix: String) -> String {
        var value = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if value.hasPrefix(prefix) {
            value = String(value.dropFirst(prefix.count))
        }
        guard !["", "free", "none", "unknown"].contains(value) else { return "" }
        return value
            .split(whereSeparator: { $0 == "_" || $0 == "-" || $0 == " " })
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    /// Time marker: a tick on the progress bars at the point the current period has reached,
    /// so usage can be read against how much of the window is gone.
    @Published var showTimeMarker: Bool {
        didSet {
            defaults.set(showTimeMarker, forKey: "showTimeMarker")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Compact menu bar: each limit is its percentage as plain text, with no ring or shape around it.
    @Published var compactMenuBar: Bool {
        didSet {
            defaults.set(compactMenuBar, forKey: "compactMenuBar")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// A mark on the menu bar and a line in the popover while Claude or Codex reports a problem
    @Published var showServiceStatus: Bool {
        didSet { defaults.set(showServiceStatus, forKey: "showServiceStatus") }
    }

    /// The popover's Usage tab: cost of the last days and which sessions are still in the cache
    @Published var showUsageTab: Bool {
        didSet { defaults.set(showUsageTab, forKey: "showUsageTab") }
    }

    /// The open Claude Code and Codex sessions at the end of the popover
    @Published var showLiveSessions: Bool {
        didSet { defaults.set(showLiveSessions, forKey: "showLiveSessions") }
    }

    /// How the popover lists the limits
    @Published var limitListStyle: LimitListStyle {
        didSet {
            defaults.set(limitListStyle.rawValue, forKey: "limitListStyle")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    var compactPopover: Bool { limitListStyle == .compact }

    /// Pace-aware bar colours: escalate on the projected end-of-window figure rather than on
    /// current usage, so the colour answers "will I hit the cap" instead of "where am I now".
    @Published var paceAwareBarColors: Bool {
        didSet {
            defaults.set(paceAwareBarColors, forKey: "paceAwareBarColors")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Battery style display: show remaining capacity instead of used percentage.
    /// Flips the displayed number and the ring/bar fill everywhere; status colors stay keyed off used.
    @Published var showRemainingPercentage: Bool {
        didSet {
            defaults.set(showRemainingPercentage, forKey: "showRemainingPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Refresh mode (smart, fixed or manual)
    @Published var refreshMode: RefreshMode {
        didSet {
            defaults.set(refreshMode.rawValue, forKey: "refreshMode")
            NotificationCenter.default.post(name: .refreshIntervalChanged, object: nil)
        }
    }
    
    /// Data refresh interval (seconds), used in fixed mode only
    @Published var refreshInterval: Int {
        didSet {
            defaults.set(refreshInterval, forKey: "refreshInterval")
            NotificationCenter.default.post(name: .refreshIntervalChanged, object: nil)
        }
    }
    
    /// App interface language
    @Published var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: "language")
            NotificationCenter.default.post(name: .languageChanged, object: nil)
        }
    }

    /// Appearance persistence, applying it to NSApp and watching the system theme all live in AppearanceManager, so this is only a forwarding facade.
    /// A computed property still forms a ReferenceWritableKeyPath, so the $settings.appearance two way binding is unaffected.
    let appearanceManager = AppearanceManager()

    var appearance: AppAppearance {
        get { appearanceManager.appearance }
        set { appearanceManager.appearance = newValue }
    }

    /// Time format preference
    @Published var timeFormatPreference: TimeFormatPreference {
        didSet {
            defaults.set(timeFormatPreference.rawValue, forKey: "timeFormatPreference")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Smart or custom, from when it was one choice for everything. Now what every page of the Accounts tab starts with.
    @Published var displayMode: DisplayMode {
        didSet {
            defaults.set(displayMode.rawValue, forKey: "displayMode")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Smart or custom for each page of the Accounts tab, by its id. One that is missing follows `displayMode`.
    @Published private var displayModes: [String: String] = (UserDefaults.standard.dictionary(forKey: "displayModes") as? [String: String]) ?? [:] {
        didSet {
            defaults.set(displayModes, forKey: "displayModes")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    func displayMode(of provider: ProviderPage) -> DisplayMode {
        displayModes[provider.id].flatMap(DisplayMode.init) ?? displayMode
    }

    func setDisplayMode(_ mode: DisplayMode, of provider: ProviderPage) {
        displayModes[provider.id] = mode.rawValue
        if let type = provider.type { tickSomething(for: type) }
    }

    /// Custom with no limit of this provider ticked
    func hasNothingTicked(for type: ProviderType) -> Bool {
        displayMode(of: type.page) == .custom && !customDisplayTypes.contains { $0.provider == type }
    }

    /// Custom starts with the two windows, or the provider would disappear the moment it was chosen
    private func tickSomething(for type: ProviderType) {
        guard hasNothingTicked(for: type) else { return }
        customDisplayTypes.formUnion(type == .claude ? [.fiveHour, .sevenDay] : [.codexPrimary, .codexSecondary])
    }

    /// The custom set of limit types (used in custom mode only)
    @Published var customDisplayTypes: Set<LimitType> {
        didSet {
            let rawValues = customDisplayTypes.map { $0.rawValue }
            defaults.set(rawValues, forKey: "customDisplayTypes")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Whether the popover should show custom mode placeholders (0% shells)
    /// The custom choice applies everywhere, the menu bar and the popover alike
    var shouldShowCustomPlaceholderInPopover: Bool {
        displayMode(of: .claude) == .custom
    }

    /// First launch flag
    @Published var isFirstLaunch: Bool {
        didSet {
            defaults.set(isFirstLaunch, forKey: "isFirstLaunch")
        }
    }
    
    /// Whether usage notifications are enabled
    @Published var notificationsEnabled: Bool {
        didSet {
            defaults.set(notificationsEnabled, forKey: "notificationsEnabled")
        }
    }

    /// Registering, unregistering and status syncing for launch at login all live in LaunchAtLoginManager, so this is only a forwarding facade.
    /// isEnabled is derived straight from SMAppService.mainApp.status (the single source of truth),
    /// so there is no stored Bool plus flag to prevent recursion, and on failure the Toggle snaps back as status stays put.
    let launchAtLoginManager = LaunchAtLoginManager()

    var launchAtLogin: Bool {
        get { launchAtLoginManager.isEnabled }
        set { launchAtLoginManager.isEnabled = newValue }
    }

    /// Launch at login state (for the UI)
    var launchAtLoginStatus: SMAppService.Status { launchAtLoginManager.status }

    // MARK: - Debug Mode (Debug builds only)

    #if DEBUG
    /// Whether debug mode is on (simulating different data scenarios)
    @Published var debugModeEnabled: Bool {
        didSet {
            defaults.set(debugModeEnabled, forKey: "debugModeEnabled")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug scenario type
    @Published var debugScenario: DebugScenario {
        didSet {
            defaults.set(debugScenario.rawValue, forKey: "debugScenario")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug 5 hour limit percentage (0-100)
    @Published var debugFiveHourPercentage: Double {
        didSet {
            defaults.set(debugFiveHourPercentage, forKey: "debugFiveHourPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug 7 day limit percentage (0-100)
    @Published var debugSevenDayPercentage: Double {
        didSet {
            defaults.set(debugSevenDayPercentage, forKey: "debugSevenDayPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug Opus limit percentage (0-100)
    @Published var debugOpusPercentage: Double {
        didSet {
            defaults.set(debugOpusPercentage, forKey: "debugOpusPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug Sonnet limit percentage (0-100)
    @Published var debugSonnetPercentage: Double {
        didSet {
            defaults.set(debugSonnetPercentage, forKey: "debugSonnetPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug Codex 5 hour window percentage (0-100)
    @Published var debugCodexPrimaryPercentage: Double {
        didSet {
            defaults.set(debugCodexPrimaryPercentage, forKey: "debugCodexPrimaryPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug Codex 7 day window percentage (0-100)
    @Published var debugCodexSecondaryPercentage: Double {
        didSet {
            defaults.set(debugCodexSecondaryPercentage, forKey: "debugCodexSecondaryPercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug Codex Extra Usage percentage (0-100)
    @Published var debugCodexExtraUsagePercentage: Double {
        didSet {
            defaults.set(debugCodexExtraUsagePercentage, forKey: "debugCodexExtraUsagePercentage")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Debug flag for whether Extra Usage is enabled
    @Published var debugExtraUsageEnabled: Bool {
        didSet {
            defaults.set(debugExtraUsageEnabled, forKey: "debugExtraUsageEnabled")
        }
    }

    /// Debug Extra Usage amount used (cents), the same unit as the real API's used_credits
    @Published var debugExtraUsageUsed: Double {
        didSet {
            defaults.set(debugExtraUsageUsed, forKey: "debugExtraUsageUsed")
        }
    }

    /// Debug Extra Usage total limit (cents), the same unit as the real API's monthly_limit, integers only
    @Published var debugExtraUsageLimit: Int {
        didSet {
            defaults.set(debugExtraUsageLimit, forKey: "debugExtraUsageLimit")
        }
    }

    /// Debug Extra Usage percentage (0-100), which also updates the used value
    @Published var debugExtraUsagePercentage: Double {
        didSet {
            defaults.set(debugExtraUsagePercentage, forKey: "debugExtraUsagePercentage")
            // Also update the used value (cents)
            debugExtraUsageUsed = Double(debugExtraUsageLimit) * (debugExtraUsagePercentage / 100.0)
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Whether to simulate an available update (for debugging)
    @Published var simulateUpdateAvailable: Bool {
        didSet {
            defaults.set(simulateUpdateAvailable, forKey: "simulateUpdateAvailable")
            // Post a notification so MenuBarManager rechecks the update state
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Whether to show every shape icon separately in the menu bar (for debugging, handy for screenshots)
    @Published var debugShowAllShapesIndividually: Bool {
        didSet {
            defaults.set(debugShowAllShapesIndividually, forKey: "debugShowAllShapesIndividually")
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    /// Whether to keep the detail window open at all times (for debugging, handy for recording animations)
    @Published var debugKeepDetailWindowOpen: Bool {
        didSet {
            defaults.set(debugKeepDetailWindowOpen, forKey: "debugKeepDetailWindowOpen")
        }
    }

    /// Debug scenarios
    enum DebugScenario: String, CaseIterable {
        case realData = "real"              // Real API data
        case fiveHourOnly = "five_hour"     // 5 hour limit only
        case sevenDayOnly = "seven_day"     // 7 day limit only
        case both = "both"                  // Both kinds of limit
        case allFive = "all_five"           // All 5 limits (v2.0 test)

        var displayName: String {
            switch self {
            case .realData:
                return "Real data"
            case .fiveHourOnly:
                return "5 hour limit only"
            case .sevenDayOnly:
                return "7 day limit only"
            case .both:
                return "Both limits"
            case .allFive:
                return "All five limits"
            }
        }
    }
    #endif

    // MARK: - Smart mode internal state (not persisted, delegated to the pure SmartRefreshPolicy state machine)

    /// The 4 level monitoring mode state machine behind smart refresh (pure logic, unit testable on its own, see Helpers/SmartRefreshPolicy.swift)
    private let smartRefreshPolicy = SmartRefreshPolicy()

    /// The percentage from the last check (used to detect changes)
    var lastUtilization: Double? {
        get { smartRefreshPolicy.lastUtilization }
        set { smartRefreshPolicy.lastUtilization = newValue }
    }

    /// Number of consecutive unchanged polls
    var unchangedCount: Int {
        get { smartRefreshPolicy.unchangedCount }
        set { smartRefreshPolicy.unchangedCount = newValue }
    }

    /// Current monitoring mode (used in smart mode)
    var currentMonitoringMode: MonitoringMode {
        get { smartRefreshPolicy.currentMode }
        set { smartRefreshPolicy.currentMode = newValue }
    }

    // MARK: - Initialization
    
    /// Detect the system language and map it onto a language the app supports
    /// - Returns: the AppLanguage closest to the system language
    private static func detectSystemLanguage() -> AppLanguage {
        let systemLanguage = Locale.preferredLanguages.first ?? "en"

        // Match the system language prefix against the languages the app supports
        if systemLanguage.hasPrefix("zh-Hans") {
            return .chinese
        } else if systemLanguage.hasPrefix("zh-Hant") || systemLanguage.hasPrefix("zh-HK") || systemLanguage.hasPrefix("zh-TW") {
            return .chineseTraditional
        } else if systemLanguage.hasPrefix("ja") {
            return .japanese
        } else if systemLanguage.hasPrefix("ko") {
            return .korean
        } else if systemLanguage.hasPrefix("fr") {
            return .french
        } else if systemLanguage.hasPrefix("de") {
            return .german
        } else {
            return .english  // English by default
        }
    }
    
    /// Private initializer (singleton)
    /// Loads sensitive data from the Keychain and everything else from UserDefaults
    private init() {
        // MARK: - Load non sensitive settings from UserDefaults

        // No longer a setting: the menu bar shows figures when it has them and the app icon when it
        // does not. The stored key is ignored, or an old choice would be stuck with no UI for it.
        self.iconDisplayMode = .percentageOnly
        
        if let styleString = defaults.string(forKey: "iconStyleMode"),
           let style = IconStyleMode(rawValue: styleString) {
            self.iconStyleMode = style
        } else {
            // Color by default: the status colors carry the information, monochrome is the opt-in
            self.iconStyleMode = .colorTranslucent
        }

        if let data = defaults.data(forKey: "account.plans"),
           let plans = try? JSONDecoder().decode([String: AccountPlan].self, from: data) {
            self.accountPlans = plans
        } else {
            // Until plans were kept per account there was one of each, for the current account
            var plans: [String: AccountPlan] = [:]
            if let id = accountStore.currentAccount?.id {
                plans[id.uuidString] = AccountPlan(
                    tier: defaults.string(forKey: "claude.subscriptionTier") ?? "",
                    rateLimitTier: defaults.string(forKey: "claude.rateLimitTier") ?? ""
                )
            }
            if let id = accountStore.currentCodexAccount?.id {
                plans[id.uuidString] = AccountPlan(
                    tier: defaults.string(forKey: "codex.planType") ?? "",
                    displayName: defaults.string(forKey: "codex.planDisplayName") ?? ""
                )
            }
            self.accountPlans = plans
        }
        
        // Load the refresh mode, smart by default
        if let modeString = defaults.string(forKey: "refreshMode"),
           let mode = RefreshMode(rawValue: modeString) {
            self.refreshMode = mode
        } else {
            self.refreshMode = .smart
        }
        
        let savedRefreshInterval = defaults.integer(forKey: "refreshInterval")
        self.refreshInterval = savedRefreshInterval > 0 ? savedRefreshInterval : 180 // 3 minutes by default
        
        if let langString = defaults.string(forKey: "language"),
           let lang = AppLanguage(rawValue: langString) {
            self.language = lang
        } else {
            // Use the system language on first launch
            self.language = Self.detectSystemLanguage()
        }

        // Appearance loading moved into AppearanceManager.init()

        // Always follow the system. The Time Format card was removed from the General tab, so a
        // stored 12 or 24 hour choice would be stuck with no way to change it; ignoring the key
        // means everyone follows the system rather than only new installs.
        self.timeFormatPreference = .system

        // Load the display mode, smart by default
        if let modeString = defaults.string(forKey: "displayMode"),
           let mode = DisplayMode(rawValue: modeString) {
            self.displayMode = mode
        } else {
            self.displayMode = .smart
        }

        // Load the custom display types, the 5 hour and 7 day limits by default
        if let rawValues = defaults.array(forKey: "customDisplayTypes") as? [String] {
            self.customDisplayTypes = Set(rawValues.compactMap { LimitType(rawValue: $0) })
        } else {
            self.customDisplayTypes = Self.defaultCustomDisplayTypes
        }

        // Check for a first launch (no saved authentication means this is the first launch)
        if !defaults.bool(forKey: "hasLaunched") {
            self.isFirstLaunch = true
            defaults.set(true, forKey: "hasLaunched")
        } else {
            self.isFirstLaunch = false
        }
        
        // Load the notification setting, on by default
        self.notificationsEnabled = defaults.object(forKey: "notificationsEnabled") as? Bool ?? true

        // Load the remaining percentage display, off (show used) by default
        self.showRemainingPercentage = defaults.bool(forKey: "showRemainingPercentage")

        // Load the pace-aware bar colors, off (color on current usage) by default
        self.paceAwareBarColors = defaults.bool(forKey: "paceAwareBarColors")

        // Load the time marker, off by default
        self.showTimeMarker = defaults.bool(forKey: "showTimeMarker")

        // Load the compact menu bar, off (rings) by default
        self.compactMenuBar = defaults.bool(forKey: "compactMenuBar")
        // It was a Compact List switch before there was a third style
        self.limitListStyle = defaults.string(forKey: "limitListStyle").flatMap(LimitListStyle.init)
            ?? (defaults.bool(forKey: "compactPopover") ? .compact : .standard)
        self.showServiceStatus = defaults.object(forKey: "showServiceStatus") as? Bool ?? true
        self.showUsageTab = defaults.object(forKey: "showUsageTab") as? Bool ?? true
        self.showLiveSessions = defaults.object(forKey: "showLiveSessions") as? Bool ?? true

        // Launch at login loading moved into LaunchAtLoginManager.init()

        // MARK: - Initialize the debug mode settings

        #if DEBUG
        self.debugModeEnabled = defaults.bool(forKey: "debugModeEnabled")
        self.debugScenario = DebugScenario(
            rawValue: defaults.string(forKey: "debugScenario") ?? "real"
        ) ?? .realData
        self.debugFiveHourPercentage = defaults.object(forKey: "debugFiveHourPercentage") as? Double ?? 55.0
        self.debugSevenDayPercentage = defaults.object(forKey: "debugSevenDayPercentage") as? Double ?? 66.0
        self.debugOpusPercentage = defaults.object(forKey: "debugOpusPercentage") as? Double ?? 77.0
        self.debugSonnetPercentage = defaults.object(forKey: "debugSonnetPercentage") as? Double ?? 88.0
        self.debugCodexPrimaryPercentage = defaults.object(forKey: "debugCodexPrimaryPercentage") as? Double ?? 42.0
        self.debugCodexSecondaryPercentage = defaults.object(forKey: "debugCodexSecondaryPercentage") as? Double ?? 58.0
        self.debugCodexExtraUsagePercentage = defaults.object(forKey: "debugCodexExtraUsagePercentage") as? Double ?? 35.0
        self.debugExtraUsageEnabled = defaults.object(forKey: "debugExtraUsageEnabled") as? Bool ?? true
        self.debugExtraUsageUsed = defaults.object(forKey: "debugExtraUsageUsed") as? Double ?? 3050.0
        self.debugExtraUsageLimit = defaults.object(forKey: "debugExtraUsageLimit") as? Int ?? 5000
        self.debugExtraUsagePercentage = defaults.object(forKey: "debugExtraUsagePercentage") as? Double ?? 61.0
        self.simulateUpdateAvailable = defaults.bool(forKey: "simulateUpdateAvailable")
        self.debugShowAllShapesIndividually = defaults.bool(forKey: "debugShowAllShapesIndividually")
        self.debugKeepDetailWindowOpen = defaults.bool(forKey: "debugKeepDetailWindowOpen")
        #endif

        // Account loading and migration, launch at login registration state, applying the appearance and watching the system theme
        // each moved into the init() of AccountStore / LaunchAtLoginManager / AppearanceManager;
        // all that is left here is forwarding their objectWillChange, so the SwiftUI views using
        // @ObservedObject var settings = UserSettings.shared refresh when those child objects change.
        for publisher in [accountStore.objectWillChange, launchAtLoginManager.objectWillChange, appearanceManager.objectWillChange] {
            publisher
                .sink { [weak self] _ in self?.objectWillChange.send() }
                .store(in: &cancellables)
        }

        // Sync the system's real launch at login state (LaunchAtLoginManager.init only read one snapshot,
        // so refresh once here in case the user changed it in System Settings before the app started)
        syncLaunchAtLoginStatus()
    }
    
    // MARK: - Computed Properties

    /// The Locale the app currently uses (from the language the user chose)
    var appLocale: Locale {
        return language.locale
    }

    /// Check whether authentication is configured
    /// An OAuth account counts as valid on its refresh_token alone (the sk-ant-ort01- prefix);
    /// a session cookie account still needs both organizationId and sessionKey to be non empty.
    /// False as well while Claude is switched off.
    var hasValidCredentials: Bool {
        guard !isSwitchedOff(.claude), !sessionKey.isEmpty else { return false }
        if sessionKey.hasPrefix("sk-ant-ort01-") { return true }
        return !organizationId.isEmpty
    }

    /// Whether there is anything to track: an account of either provider, or one of the other tools switched on
    var hasAnyValidCredentials: Bool {
        return hasValidCredentials || hasValidCodexCredentials || !ToolsStore.shared.tracked.isEmpty
    }

    /// Validate the organization ID format
    /// - Parameter id: the organization ID to validate
    /// - Returns: true when the format is valid (a UUID)
    func isValidOrganizationId(_ id: String) -> Bool {
        // An organization ID should be a UUID
        let uuidRegex = "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
        let predicate = NSPredicate(format: "SELF MATCHES %@", uuidRegex)
        return predicate.evaluate(with: id)
    }

    /// Validate the session key format
    /// - Parameter key: the session key to validate
    /// - Returns: true when the format is valid
    func isValidSessionKey(_ key: String) -> Bool {
        // A session key should be non empty and of a plausible length
        // A typical session key is 20 to 200 characters
        return !key.isEmpty && key.count >= 20 && key.count <= 500
    }
    
    /// Get the refresh interval currently in effect (seconds)
    /// - Returns: in smart mode the current monitoring mode's interval, in fixed mode the interval the user set,
    ///   in manual mode nil
    var effectiveRefreshInterval: Int? {
        switch refreshMode {
        case .smart:
            return currentMonitoringMode.interval
        case .fixed:
            return refreshInterval
        case .manual:
            return nil
        }
    }
    
    // MARK: - Public Methods

    /// Reset to the default settings
    /// Resets only the non sensitive settings, authentication is untouched
    func resetToDefaults() {
        appearance = .system
        iconDisplayMode = .percentageOnly
        iconStyleMode = .colorTranslucent
        showRemainingPercentage = false
        paceAwareBarColors = false
        showTimeMarker = false
        compactMenuBar = false
        limitListStyle = .standard
        showServiceStatus = true
        showUsageTab = true
        showLiveSessions = true
        refreshMode = .smart
        refreshInterval = 180  // 3 minutes by default in fixed mode
        language = Self.detectSystemLanguage()
        timeFormatPreference = .system
        displayMode = .smart
        displayModes = [:]
        customDisplayTypes = Self.defaultCustomDisplayTypes
        notificationsEnabled = true

        // Reset the smart mode state
        lastUtilization = nil
        unchangedCount = 0
        currentMonitoringMode = .active
    }
    
    /// Clear all authentication data
    /// Deletes the organization ID and session key from the Keychain
    func clearCredentials() {
        keychain.deleteCredentials()
        organizationId = ""
        sessionKey = ""
        Logger.settings.notice("Cleared all credentials")
    }
    
    /// Update the smart monitoring mode
    /// Adjust the refresh interval from how the usage percentage moves
    /// - Parameter currentUtilization: the current usage percentage
    func updateSmartMonitoringMode(currentUtilization: Double) {
        updateSmartMonitoringMode(providerUtilizations: [.claude: currentUtilization])
    }

    /// Update the smart monitoring mode
    /// Any provider whose usage changed switches back to active mode; only when nothing changed does the quiet count build up.
    /// The state machine itself lives in SmartRefreshPolicy (pure logic, unit testable); this only handles the two side effects, logging and notifications.
    /// - Parameter providerUtilizations: provider usage percentages fetched successfully this round
    func updateSmartMonitoringMode(providerUtilizations: [ProviderType: Double]) {
        // Only does anything in smart mode
        guard refreshMode == .smart else { return }

        let previousMode = smartRefreshPolicy.currentMode
        let modeChanged = smartRefreshPolicy.update(providerUtilizations: providerUtilizations)

        if modeChanged {
            logModeTransition(from: previousMode, to: smartRefreshPolicy.currentMode)
            NotificationCenter.default.post(name: .refreshIntervalChanged, object: nil)
        }
    }

    /// Usage moved on an account the policy above does not follow, or Claude Code or Codex is being
    /// used on this Mac: go back to the active interval
    func noteUsageActivity() {
        guard refreshMode == .smart else { return }
        unchangedCount = 0
        guard currentMonitoringMode != .active else { return }
        currentMonitoringMode = .active
        NotificationCenter.default.post(name: .refreshIntervalChanged, object: nil)
    }

    /// Log a mode switch
    /// - Parameters:
    ///   - from: the old mode
    ///   - to: the new mode
    private func logModeTransition(from: MonitoringMode, to: MonitoringMode) {
        let modeNames: [MonitoringMode: String] = [
            .active: "active (1 min)",
            .idleShort: "short idle (3 min)",
            .idleMedium: "medium idle (5 min)",
            .idleLong: "long idle (10 min)"
        ]
        Logger.settings.debug("Monitoring mode change: \(modeNames[from] ?? "") -> \(modeNames[to] ?? "")")
    }

    /// Reset the smart monitoring mode state
    /// Called when switching to fixed mode, or on a manual refresh
    func resetSmartMonitoringState() {
        smartRefreshPolicy.reset()
    }

    // MARK: - Account Management (v2.1.0)
    // The real storage and persistence lives in AccountStore (Models/AccountStore.swift), this is only a forwarding facade
    // that keeps the call sites unchanged. addCodexAccount also initializes the display types for a "first Codex account",
    // because that part reads displayMode and customDisplayTypes, which are UserSettings' own business.

    /// Add a new account
    /// - Parameter account: the account to add
    func addAccount(_ account: Account) {
        setSwitchedOff(.claude, false)
        accountStore.addAccount(account)
    }

    /// Delete an account
    /// - Parameter account: the account to delete
    func removeAccount(_ account: Account) {
        accountStore.removeAccount(account)
        forget(account)
    }

    /// Store a finished Claude login and put it on show, renewing the entry when it is already listed
    @discardableResult
    func storeLogin(_ account: Account) -> Account {
        setSwitchedOff(.claude, false)
        return accountStore.storeLogin(account)
    }

    /// Update account information
    /// - Parameters:
    ///   - account: the account to update
    ///   - alias: new alias (optional)
    func updateAccount(_ account: Account, alias: String?) {
        accountStore.updateAccount(account, alias: alias)
    }

    /// Account list used for display
    var displayAccounts: [Account] { accountStore.displayAccounts }

    /// Display name of the current account
    var currentAccountName: String? { accountStore.currentAccountName }

    // MARK: - Codex Account Management

    @discardableResult
    func addCodexAccount(_ account: Account) -> Account {
        setSwitchedOff(.codex, false)
        let (stored, wasFirstCodexAccount) = accountStore.addCodexAccount(account)
        if wasFirstCodexAccount {
            tickSomething(for: .codex)
        }
        return stored
    }

    func recordCodexWorkspace(_ workspaceId: String, for id: UUID) {
        accountStore.recordCodexWorkspace(workspaceId, for: id)
    }

    func removeCodexAccount(_ account: Account) {
        accountStore.removeCodexAccount(account)
        forget(account)
    }

    /// Drop what was cached about an account that is gone
    private func forget(_ account: Account) {
        accountPlans[account.id.uuidString] = nil
        noteLogin(of: account.id, isDead: false)
        AccountUsageCache.remove(account.id)
        keepSomethingOn()
    }

    func updateCodexAccount(_ account: Account, alias: String?) {
        accountStore.updateCodexAccount(account, alias: alias)
    }

    /// Silently update one account's session token (does not post accountChanged): only the persisted
    /// data changes, no refetch loop is triggered
    func silentlyUpdateCodexSessionToken(_ token: String, for id: UUID?) {
        accountStore.silentlyUpdateCodexSessionToken(token, for: id)
    }

    func silentlyUpdateClaudeSessionToken(_ token: String, for id: UUID?) {
        accountStore.silentlyUpdateClaudeSessionToken(token, for: id)
    }

    // MARK: - Launch at Login Management
    // Registering, unregistering and status syncing all live in LaunchAtLoginManager, so only one forwarding method is left here,
    // for TokenWatchApp (didBecomeActive) and the settings page (onAppear).

    /// Read the real launch at login state from the system and update the UI
    func syncLaunchAtLoginStatus() {
        launchAtLoginManager.refreshStatus()
    }

    // MARK: - Display Logic Helper Methods (v2.0)

    /// Get the list of limit types to show right now
    /// - Parameters:
    ///   - usageData: Claude usage data
    ///   - codexUsageData: Codex usage data (optional, passed in when there is a Codex account)
    /// - Returns: the limit types to show, in display order
    func getActiveDisplayTypes(usageData: UsageData?, codexUsageData: CodexUsageData? = nil) -> [LimitType] {
        var types: [LimitType] = []

        if displayMode(of: .claude) == .custom {
            // The ticked ones, whether there is data for them or not
            types += [.fiveHour, .sevenDay, .extraUsage, .opusWeekly, .sonnetWeekly].filter(customDisplayTypes.contains)
        } else if let data = usageData {
            // Everything there is data for. The 5 hour and 7 day limits always show, every account is bound by those two.
            types += [.fiveHour, .sevenDay]
            if data.extraUsage?.enabled == true { types.append(.extraUsage) }
            if data.opus != nil { types.append(.opusWeekly) }
            if data.sonnet != nil { types.append(.sonnetWeekly) }
        }

        if displayMode(of: .codex) == .custom {
            // Only with a Codex account, except in the debug mock mode
            var hasCodex = !shownCodexAccounts.isEmpty
            #if DEBUG
            if debugModeEnabled { hasCodex = true }
            #endif
            guard hasCodex else { return types }
            types += [.codexPrimary, .codexSecondary, .codexExtraUsage].filter { type in
                // Some Codex plans (self_serve_business_prolite) have no 5 hour window at all: the API and
                // the Codex CLI both see only the 7 day one. Drop the row once data has arrived without it,
                // rather than rendering a permanent empty "5-Hour Limit · -" bar. Kept while still loading.
                if type == .codexPrimary, let codex = codexUsageData, codex.primary == nil { return false }
                return customDisplayTypes.contains(type)
            }
        } else if let codex = codexUsageData {
            // Unlike Claude's, either window can be missing
            if codex.primary != nil { types.append(.codexPrimary) }
            if codex.secondary != nil { types.append(.codexSecondary) }
            if codex.extraUsage?.enabled == true { types.append(.codexExtraUsage) }
        }
        return types
    }

    /// Smart leaves a limit out of the menu bar while it reads 0%, and it comes back once it is used.
    /// Menu bar only: the dropdown still lists it, and Custom shows whatever is ticked.
    func isLeftOutOfMenuBar(percentage: Double, of provider: ProviderPage) -> Bool {
        displayMode(of: provider) == .smart && Int(percentage) == 0
    }

    /// Decide whether the current configuration can use a color theme
    /// - Returns: true when a color theme is available
    func canUseColoredTheme(usageData: UsageData?) -> Bool {
        let activeTypes = getActiveDisplayTypes(usageData: usageData)

        // Every limit type supports colored display now
        // A color theme works as long as there is an icon
        return !activeTypes.isEmpty
    }
}

// MARK: - Notification Names

/// Settings notification name extensions
// Note: the notification names now live in NotificationNames.swift
// Imported here for backward compatibility
