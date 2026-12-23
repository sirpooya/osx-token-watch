//
//  ExtraAccountsUsage.swift
//  TokenWatch
//

import Combine
import Foundation
import OSLog

/// One account's figures, the shape the menu bar and the popover draw several accounts from
struct AccountUsage: Identifiable {
    var account: Account
    var claude: UsageData?
    var codex: CodexUsageData?
    /// Why the last fetch failed. The figures above stay on screen next to it.
    var error: String?
    /// The login itself is dead, so only signing in again helps
    var needsSignIn = false
    var updatedAt: Date?

    var id: UUID { account.id }
    var hasData: Bool { claude != nil || codex != nil }

    /// Usage that counts as activity for the smart refresh, whichever provider it is
    fileprivate var activity: Double? {
        claude?.percentage
            ?? [codex?.primary?.percentage, codex?.secondary?.percentage].compactMap { $0 }.max()
    }

    fileprivate var nextReset: Date? {
        [claude?.fiveHour?.resetsAt, claude?.sevenDay?.resetsAt, codex?.primary?.resetsAt, codex?.secondary?.resetsAt]
            .compactMap { $0 }
            .filter { $0 > Date() }
            .min()
    }
}

/// The last good figures per account, so a launch, or an account moving between the current slot and
/// the extra ones, has numbers to show at once. Percentages and reset times only, no credentials.
enum AccountUsageCache {
    struct Entry: Codable {
        var claude: UsageData?
        var codex: CodexUsageData?
        var fetchedAt: Date

        /// Recent enough that fetching again would only spend a request against the rate limit
        var isFresh: Bool { Date().timeIntervalSince(fetchedAt) < 120 }
    }

    private static func key(_ id: UUID) -> String { "usageCache.\(id.uuidString)" }

    static func save(_ entry: Entry, for id: UUID?) {
        guard let id, let data = try? JSONEncoder().encode(entry) else { return }
        UserDefaults.standard.set(data, forKey: key(id))
    }

    static func load(_ id: UUID?) -> Entry? {
        guard let id, let data = UserDefaults.standard.data(forKey: key(id)) else { return nil }
        return try? JSONDecoder().decode(Entry.self, from: data)
    }

    static func remove(_ id: UUID) { UserDefaults.standard.removeObject(forKey: key(id)) }
}

/// Polls every account on show except the current ones, which `DataRefreshManager` polls itself.
/// It drives this one from the same timer, but each account has its own request, its own error and
/// its own 429 pause, so one that fails never holds up the others.
final class ExtraAccountsUsage: ObservableObject {
    /// In the order the accounts are listed, Claude first
    @Published private(set) var items: [AccountUsage] = []

    private final class Poller {
        let claude: ClaudeAPIService?
        let codex: CodexAPIService?
        var isFetching = false
        var backoffUntil: Date?
        var rateLimitsInARow = 0
        var resetRefresh: DispatchWorkItem?

        init(_ account: Account) {
            claude = account.provider == .claude ? ClaudeAPIService(accountId: account.id) : nil
            codex = account.provider == .codex ? CodexAPIService(accountId: account.id) : nil
        }

        deinit { resetRefresh?.cancel() }
    }

    private let settings = UserSettings.shared
    private var pollers: [UUID: Poller] = [:]
    private var storeChanges: AnyCancellable?

    /// Follow the account list from here on
    func start() {
        guard storeChanges == nil else { return sync() }
        storeChanges = settings.accountStore.objectWillChange
            .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
        sync()
    }

    /// Match the list to the accounts on show, and fetch the ones that just joined
    private func sync() {
        let wanted = settings.shownClaudeAccounts.filter { $0.id != settings.currentAccount?.id }
            + settings.shownCodexAccounts.filter { $0.id != settings.currentCodexAccount?.id }
        let isUnchanged = wanted.map(\.id) == items.map(\.id)
            && wanted.map(\.displayName) == items.map(\.account.displayName)
        guard !isUnchanged else { return }

        pollers = pollers.filter { id, _ in wanted.contains { $0.id == id } }
        var joined: [UUID] = []
        items = wanted.map { account in
            if var item = items.first(where: { $0.id == account.id }) {
                item.account = account
                return item
            }
            pollers[account.id] = Poller(account)
            let cached = AccountUsageCache.load(account.id)
            if cached?.isFresh != true { joined.append(account.id) }
            return AccountUsage(account: account, claude: cached?.claude, codex: cached?.codex, updatedAt: cached?.fetchedAt)
        }
        joined.forEach { fetch($0) }
    }

    /// - Parameter force: the user asked, so a 429 pause is ignored
    func refresh(force: Bool = false) {
        items.forEach { fetch($0.id, force: force) }
    }

    /// After a new login: try the accounts that were stuck on a dead one
    func retryFailed() {
        items.filter { $0.error != nil }.forEach { fetch($0.id, force: true) }
    }

    private func fetch(_ id: UUID, force: Bool = false) {
        guard let poller = pollers[id], !poller.isFetching else { return }
        if !force, let until = poller.backoffUntil, until > Date() { return }
        poller.isFetching = true

        Task { @MainActor [weak self] in
            var entry = AccountUsageCache.Entry(fetchedAt: Date())
            var failure: Error?
            if let service = poller.claude {
                switch await service.fetchUsageResult() {
                case .success(let data): entry.claude = data
                case .failure(let error): failure = error
                }
            } else if let service = poller.codex {
                switch await service.fetchUsageResult() {
                case .success(let data): entry.codex = data
                case .failure(let error): failure = error
                }
            }
            poller.isFetching = false
            // Gone or replaced while the request was on its way
            guard let self, self.pollers[id] === poller,
                  let index = self.items.firstIndex(where: { $0.id == id }) else { return }
            if let failure {
                self.fail(index, poller, failure)
            } else {
                entry.fetchedAt = Date()
                self.succeed(index, poller, entry)
            }
        }
    }

    private func succeed(_ index: Int, _ poller: Poller, _ entry: AccountUsageCache.Entry) {
        let old = items[index]
        var item = old
        item.claude = entry.claude
        item.codex = entry.codex
        item.error = nil
        item.needsSignIn = false
        settings.noteLogin(of: item.id, isDead: false)
        item.updatedAt = entry.fetchedAt
        items[index] = item
        poller.backoffUntil = nil
        poller.rateLimitsInARow = 0
        AccountUsageCache.save(entry, for: item.id)

        if let claude = entry.claude {
            UsageHistoryStore.shared.record(claude, account: item.account)
        }
        if settings.notificationsEnabled {
            if let claude = entry.claude {
                NotificationManager.shared.checkAndNotify(usageData: claude, previousData: old.claude, account: item.account)
            }
            if let codex = entry.codex {
                NotificationManager.shared.checkAndNotify(codexUsageData: codex, previousData: old.codex, account: item.account)
            }
        }
        if let before = old.activity, let now = item.activity, abs(before - now) > 0.01 {
            settings.noteUsageActivity()
        }

        // One refresh right after the next reset, so a finished window does not linger until the next poll
        poller.resetRefresh?.cancel()
        if let reset = item.nextReset {
            let id = item.id
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.settings.refreshMode != .manual else { return }
                self.fetch(id)
            }
            poller.resetRefresh = work
            DispatchQueue.main.asyncAfter(deadline: .now() + reset.timeIntervalSinceNow + 5, execute: work)
        }
    }

    private func fail(_ index: Int, _ poller: Poller, _ error: Error) {
        items[index].error = error.localizedDescription
        switch error {
        case _ where UsageError.isDeadLogin(error):
            items[index].needsSignIn = true
            settings.noteLogin(of: items[index].id, isDead: true)
        case UsageError.rateLimited, UsageError.httpError(statusCode: 429):
            poller.rateLimitsInARow += 1
            // 5 min, doubling, capped at 30: the same steps as the current account's
            let pause = min(5 * 60 * pow(2, Double(poller.rateLimitsInARow - 1)), 30 * 60)
            poller.backoffUntil = Date().addingTimeInterval(pause)
        default:
            break
        }
        Logger.menuBar.info("Extra account fetch failed: \(error.localizedDescription)")
    }
}
