//
//  PanelUsageStore.swift
//  TokenWatch
//

import Combine
import Foundation

/// The figures of the panel's Usage tab. The logs are only read while that tab is open.
@MainActor
final class PanelUsageStore: ObservableObject {
    static let shared = PanelUsageStore()

    /// nil until something was read. Kept when the panel closes, so the next opening has something to show.
    @Published private(set) var usage: PanelUsage?
    /// Without Claude Code and Codex on this Mac there is nothing to read, and no tab
    @Published private(set) var hasLogs = false

    private var task: Task<Void, Never>?
    private var isReading = false
    private static let interval: UInt64 = 30_000_000_000

    /// Called right before the panel opens
    func prepare() {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        hasLogs = DemoRun.isOn || [".claude/projects", ".codex/sessions"].contains {
            FileManager.default.fileExists(atPath: home.appendingPathComponent($0).path)
        }
    }

    func start() {
        stop()
        #if DEBUG
        if DemoRun.isOn {
            usage = .sample
            return
        }
        #endif
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.read()
                try? await Task.sleep(nanoseconds: Self.interval)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    /// One at a time: the very first read takes a while, and the tab can be closed and opened again during it
    private func read() {
        guard !isReading else { return }
        isReading = true
        let isFirst = usage == nil
        let results = AsyncStream<PanelUsage> { stream in
            Task.detached(priority: .userInitiated) {
                InsightsStore.readPanelUsage(showsSaved: isFirst) { stream.yield($0) }
                stream.finish()
            }
        }
        Task {
            for await result in results { usage = result }
            isReading = false
        }
    }
}

#if DEBUG
private extension PanelUsage {
    /// Made up, for the demo
    static var sample: PanelUsage {
        let now = Date()
        let today = Calendar.current.startOfDay(for: now)
        func amount(_ cost: Double) -> UsageAmount {
            var amount = UsageAmount()
            amount.parts.cacheRead = cost
            amount.cacheRead = Int(cost * 1_100_000)
            return amount
        }
        let shape = [0.7, 0.9, 0.3, 0.2, 1.1, 1.0, 0.8]
        let days = (0..<dayCount).reversed().map { back -> Day in
            let size = back == 0 ? 0.6 : shape[back % 7]
            return Day(date: Calendar.current.date(byAdding: .day, value: -back, to: today) ?? today, models: [
                Model(provider: .claude, id: "claude-opus-5-6"): amount(41.2 * size),
                Model(provider: .claude, id: "claude-sonnet-5-6"): amount(9.6 * size),
                Model(provider: .codex, id: "gpt-6.2-sol"): amount(14.8 * size)
            ])
        }
        func cache(_ provider: ProviderType, _ title: String, _ project: String, minutes: Double, _ tokens: Int) -> SessionCache {
            let last = now.addingTimeInterval(-minutes * 60)
            return SessionCache(id: title, provider: provider, title: title, project: project, lastReply: last,
                                expires: provider == .claude ? last.addingTimeInterval(3600) : nil, tokens: tokens, share: 0.94)
        }
        return PanelUsage(days: days, caches: [
            cache(.claude, "Search page", "shop-web", minutes: 4, 184_000), cache(.codex, "Login screen", "mobile-app", minutes: 18, 96_000),
            cache(.claude, "Checkout tests", "shop-api", minutes: 41, 61_000), cache(.claude, "Release notes", "docs-site", minutes: 72, 412_000),
            cache(.claude, "Move the images to the new server", "internal-tools", minutes: 190, 238_000), cache(.claude, "Dark mode", "shop-web", minutes: 230, 88_000)
        ])
    }
}
#endif
