//
//  UsageHistoryStore.swift
//  TokenWatch
//
//  Keeps the last 90 days of limits for the Claude Limits card and the Pace widgets. A file of its own and
//  not UserDefaults: macOS stops saving any setting of an app once they are over 4 MB together.
//

import Combine
import Foundation
import OSLog

@MainActor
final class UsageHistoryStore: ObservableObject {
    static let shared = UsageHistoryStore()

    @Published private(set) var history: UsageHistoryData

    /// Every fetch is reported, one sample per account and five minutes is kept
    private static let usageSpacing: TimeInterval = 5 * 60
    private static let billingSpacing: TimeInterval = 60 * 60
    private static let keptFor: TimeInterval = 90 * 24 * 60 * 60

    private let file = URL.applicationSupportDirectory.appending(path: "in.pooya.tokenwatch/usageHistory.json")

    private init() {
        history = UsageHistoryData()
        if let data = try? Data(contentsOf: file) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            do {
                history = try decoder.decode(UsageHistoryData.self, from: data)
            } catch {
                Logger.settings.error("Reading the usage history failed: \(error.localizedDescription)")
            }
        }
        // Samples without an account are from when only the current one was recorded
        guard let key = UserSettings.shared.currentAccount?.historyKey else { return }
        for index in history.usage.indices where history.usage[index].account == nil {
            history.usage[index].account = key
        }
    }

    func record(_ data: UsageData, account: Account?) {
        // Made-up figures must never land in the real history
        guard !DemoRun.isOn, data.fiveHour != nil || data.sevenDay != nil else { return }
        let key = account?.historyKey
        let last = history.usage.last { $0.account == key }
        guard Self.isDue(after: last?.timestamp, spacing: Self.usageSpacing) else { return }

        let models = data.weeklyModels.compactMap { model in model.modelName.map { ($0, model.limit.percentage) } }
        history.usage.append(UsageSnapshot(
            timestamp: Date(),
            sessionPercentage: data.fiveHour?.percentage,
            weeklyPercentage: data.sevenDay?.percentage,
            modelPercentages: Dictionary(models) { _, newest in newest },
            account: key
        ))
        save()
    }

    func recordBilling(spendCents: Int, currency: String) {
        guard Self.isDue(after: history.billing.last?.timestamp, spacing: Self.billingSpacing) else { return }
        history.billing.append(BillingSnapshot(timestamp: Date(), spendCents: spendCents, currency: currency))
        save()
    }

    private static func isDue(after last: Date?, spacing: TimeInterval) -> Bool {
        guard let last else { return true }
        return Date().timeIntervalSince(last) >= spacing
    }

    private func save() {
        let oldest = Date().addingTimeInterval(-Self.keptFor)
        history.usage.removeAll { $0.timestamp < oldest }
        history.billing.removeAll { $0.timestamp < oldest }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(history).write(to: file, options: .atomic)
        } catch {
            Logger.settings.error("Saving the usage history failed: \(error.localizedDescription)")
        }
    }
}
