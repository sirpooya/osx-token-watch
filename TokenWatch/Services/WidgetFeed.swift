//
//  WidgetFeed.swift
//  TokenWatch
//

import AppKit
import Combine
import OSLog
import WidgetKit

/// Writes the file the desktop widgets are drawn from, and has them drawn again when it changed
@MainActor
final class WidgetFeed {
    private let refresher: DataRefreshManager
    private var cancellables = Set<AnyCancellable>()
    private var usage: WidgetSnapshot.Usage?
    private var usageReadAt = Date.distantPast
    private var saved: WidgetSnapshot?

    private static let usageInterval: TimeInterval = 300

    init(refresher: DataRefreshManager) {
        self.refresher = refresher
        saved = WidgetSnapshot.load(from: Self.file)
        usage = saved?.usage

        // Published before the values are set, and several at a time: once things are quiet
        let changes: [AnyPublisher<Void, Never>] = [
            refresher.$usageData.map { _ in () }.eraseToAnyPublisher(),
            refresher.$codexUsageData.map { _ in () }.eraseToAnyPublisher(),
            refresher.extraAccounts.$items.map { _ in () }.eraseToAnyPublisher(),
            ConsoleAPIService.shared.$prepaidCredits.map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: .settingsChanged).map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: .accountChanged).map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: .languageChanged).map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(changes)
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.write() }
            .store(in: &cancellables)

        // A widget that shows tokens or cost says so each time it is drawn. Nobody else needs the logs read
        // in the background, so without one they are not.
        guard !DemoRun.isOn else { return }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let feed = Unmanaged<WidgetFeed>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in feed.readUsage() }
            },
            WidgetSnapshot.usageWanted as CFString, nil, .deliverImmediately)
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    /// The demo has a home folder of its own
    private static var file: URL {
        DemoRun.isOn ? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/in.pooya.tokenwatch/widget.json")
            : WidgetSnapshot.file
    }

    private func write() {
        let snapshot = WidgetSnapshot(accounts: accounts(), limits: limits(), usage: usage, credits: credits(),
                                      showsRemaining: UserSettings.shared.showRemainingPercentage,
                                      isMonochrome: UserSettings.shared.iconStyleMode == .monochrome, words: words())
        guard snapshot != saved else { return }
        do {
            try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try snapshot.save(to: Self.file)
            saved = snapshot
            if !DemoRun.isOn { WidgetCenter.shared.reloadAllTimelines() }
        } catch {
            Logger.settings.error("WidgetFeed: saving failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Accounts

    private var shownAccounts: [Account] {
        let settings = UserSettings.shared
        return settings.isCodexFirst ? settings.shownCodexAccounts + settings.shownClaudeAccounts
            : settings.shownClaudeAccounts + settings.shownCodexAccounts
    }

    private func accounts() -> [WidgetSnapshot.Account] {
        let all = shownAccounts
        return all.map { account in
            let hasSiblings = all.filter { $0.provider == account.provider }.count > 1
            return WidgetSnapshot.Account(
                id: account.id.uuidString, provider: account.provider.rawValue,
                name: account.provider.displayName + (hasSiblings ? " (\(account.displayName))" : ""),
                detail: hasSiblings ? account.displayName : nil)
        }
    }

    /// Codex's of the current account, and those of the Claude API when it is connected
    private func credits() -> [String: String] {
        var credits: [String: String] = [:]
        if let extra = refresher.codexUsageData?.extraUsage {
            credits["codex"] = extra.unlimited ? L.ExtraUsage.unlimited
                : extra.balanceValue.map { Int(max(0, $0)).formatted(.number.locale(UserSettings.shared.appLocale)) }
        } else if refresher.codexUsageData == nil {
            credits["codex"] = saved?.credits["codex"]
        }
        let console = ConsoleAPIService.shared
        if let left = console.prepaidCredits {
            credits["claude"] = left.dollars.formatted(.currency(code: left.currency ?? "USD").locale(Locale(identifier: "en_US")))
        } else if console.isConfigured {
            // Only asked for when the settings are open
            credits["claude"] = saved?.credits["claude"]
        }
        return credits
    }

    // MARK: - Limits

    private func limits() -> [WidgetSnapshot.Limit] {
        let settings = UserSettings.shared
        return shownAccounts.flatMap { account -> [WidgetSnapshot.Limit] in
            let isClaude = account.provider == .claude
            let isCurrent = account.id == (isClaude ? settings.currentAccount : settings.currentCodexAccount)?.id
            let extra = refresher.extraAccounts.items.first { $0.id == account.id }
            let claude = isClaude ? (isCurrent ? refresher.usageData : extra?.claude) : nil
            let codex = isClaude ? nil : (isCurrent ? refresher.codexUsageData : extra?.codex)
            // Not fetched yet since the app was opened: what the widgets show already stays
            guard claude != nil || codex != nil else { return saved?.limits.filter { $0.id.hasPrefix(account.id.uuidString) } ?? [] }
            let hasSiblings = (isClaude ? settings.accounts : settings.codexAccounts).count > 1

            return settings.getActiveDisplayTypes(usageData: claude, codexUsageData: codex)
                .filter { $0.provider == account.provider }
                .compactMap { type in
                    guard let reading = Self.reading(type, claude: claude, codex: codex) else { return nil }
                    let title = type.usesDashedStyle ? L.Insights.weekly : type.rowTitle(in: claude)
                    return WidgetSnapshot.Limit(
                        id: "\(account.id.uuidString)/\(type.rawValue)",
                        provider: account.provider.rawValue,
                        title: title,
                        name: "\(account.provider.displayName) · \(title)" + (hasSiblings ? " (\(account.displayName))" : ""),
                        used: reading.used.rounded(.down),
                        color: Self.color(type, used: reading.used),
                        isWeekly: type.usesDashedStyle,
                        // The page moves it by a second now and then, which is not worth drawing anything again
                        resetsAt: reading.resetsAt.map { Date(timeIntervalSince1970: ($0.timeIntervalSince1970 / 60).rounded() * 60) },
                        window: UsagePaceCalculator.windowDuration(for: type),
                        course: course(of: type, resetsAt: reading.resetsAt, account: account, model: claude)
                    )
                }
        }
    }

    /// What was recorded since the window began. Only Claude's figures are.
    private func course(of type: LimitType, resetsAt: Date?, account: Account, model: UsageData?) -> [WidgetSnapshot.Point] {
        guard account.provider == .claude, let resetsAt, let window = UsagePaceCalculator.windowDuration(for: type) else { return [] }
        let start = resetsAt.addingTimeInterval(-window)
        let name = type == .opusWeekly ? model?.opusModelName : model?.sonnetModelName
        var points: [WidgetSnapshot.Point] = []
        for sample in UsageHistoryStore.shared.history.usage where sample.timestamp > start && sample.account == account.historyKey {
            let used: Double?
            switch type {
            case .fiveHour: used = sample.sessionPercentage
            case .sevenDay: used = sample.weeklyPercentage
            default: used = name.flatMap { sample.modelPercentages[$0] }
            }
            // It only goes up in a window. A lower one is from before a reset that came a little late.
            guard let used = used?.rounded(.down) else { continue }
            points.removeAll { $0.used > used }
            if points.last?.used != used { points.append(.init(time: sample.timestamp, used: used)) }
        }
        return points
    }

    private static func reading(_ type: LimitType, claude: UsageData?, codex: CodexUsageData?) -> (used: Double, resetsAt: Date?)? {
        switch type {
        case .fiveHour: return claude?.fiveHour.map { ($0.percentage, $0.resetsAt) }
        case .sevenDay: return claude?.sevenDay.map { ($0.percentage, $0.resetsAt) }
        case .opusWeekly: return claude?.opus.map { ($0.percentage, $0.resetsAt) }
        case .sonnetWeekly: return claude?.sonnet.map { ($0.percentage, $0.resetsAt) }
        case .codexPrimary: return codex?.primary.map { ($0.percentage, $0.resetsAt) }
        case .codexSecondary: return codex?.secondary.map { ($0.percentage, $0.resetsAt) }
        case .extraUsage: return claude?.extraUsage.flatMap { $0.enabled ? $0.percentage : nil }.map { ($0, nil) }
        case .codexExtraUsage: return codex?.extraUsage.flatMap { $0.enabled ? $0.percentage : nil }.map { ($0, nil) }
        }
    }

    /// The theme's colour, the same as in the menu bar. Monochrome has none.
    private static func color(_ type: LimitType, used: Double) -> String? {
        let settings = UserSettings.shared
        guard settings.iconStyleMode != .monochrome else { return nil }
        let color = settings.paceAwareBarColors ? UsagePaceStatus.level(usedPercentage: used).nsColor : type.identityColor
        var hex: String?
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            guard let rgb = color.usingColorSpace(.sRGB) else { return }
            hex = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
        }
        return hex
    }

    private func words() -> WidgetSnapshot.Words {
        let text = L.Widget.self
        return WidgetSnapshot.Words(
            minutesLeft: text.minutesLeft, hoursMinutesLeft: text.hoursMinutesLeft, hoursLeft: text.hoursLeft, daysLeft: text.daysLeft,
            today: L.Insights.today, days7: L.History.range7d, days30: L.History.range30d, tokens: text.tokens,
            creditsLeft: text.creditsLeft, overPace: text.overPace, underPace: text.underPace, onPace: text.onPace, activity: L.Insights.activity, empty: text.empty)
    }

    // MARK: - Tokens and Cost

    private func readUsage() {
        guard Date().timeIntervalSince(usageReadAt) > Self.usageInterval else { return }
        usageReadAt = Date()
        Task {
            guard let figures = await InsightsStore.shared.widgetFigures() else { return }
            let active = ActivityLog.active(in: figures.activity)
            usage = WidgetSnapshot.Usage(
                day: Calendar.current.startOfDay(for: Date()),
                sessions: Dictionary(uniqueKeysWithValues: [("all", ProviderType?.none), ("claude", .claude), ("codex", .codex)].map { key, provider in
                    (key, L.Insights.sessionCount(figures.today.sessions.filter { provider == nil || $0.provider == provider }.count))
                }),
                days: figures.days.map { day in
                    func spend(_ provider: ProviderType) -> WidgetSnapshot.Spend {
                        let amounts = day.models.filter { $0.key.provider == provider }.values
                        // Whole cents: a tiny difference is not worth drawing anything again
                        return .init(cost: (amounts.reduce(0) { $0 + $1.cost } * 100).rounded() / 100, tokens: amounts.reduce(0) { $0 + $1.tokens })
                    }
                    return .init(claude: spend(.claude), codex: spend(.codex))
                },
                activity: figures.activity.suffix(26).map { $0.days.map(\.level) },
                streak: active.streak > 1 ? L.Share.streak(active.streak) : nil
            )
            write()
        }
    }
}
