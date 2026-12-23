//
//  PanelUsage.swift
//  TokenWatch
//
//  The panel's Usage tab: what the last 30 days cost, and which sessions are still in the cache.
//

import Foundation

nonisolated struct PanelUsage: Sendable {
    struct Model: Hashable, Sendable {
        var provider: ProviderType
        var id: String
    }

    struct Day: Identifiable, Sendable {
        var id: Date { date }
        var date: Date
        var models: [Model: UsageAmount] = [:]

        func cost(_ provider: ProviderType) -> Double {
            models.reduce(0) { $0 + ($1.key.provider == provider ? $1.value.cost : 0) }
        }
    }

    static let dayCount = 30

    /// Oldest first, the last one is today. A day without usage is in it too.
    var days: [Day] = []
    /// The one used last first
    var caches: [SessionCache] = []

    init(days: [Day], caches: [SessionCache]) {
        self.days = days
        self.caches = caches
    }

    init(index: UsageLogIndex, now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        days = (0..<Self.dayCount).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: today).map { Day(date: $0) }
        }
        let starts = days.map(\.date.timeIntervalSince1970)
        guard let first = starts.first else { return }

        var seen = Set<UInt64>()
        var prices: [String: ModelPrices?] = [:]
        // Oldest file first, and older replies are noted too: one that a resumed session copied counts where it
        // was made, as in `InsightsReport`
        for file in index.files.sorted(by: { ($0.created, $0.path) < ($1.created, $1.path) }) {
            let names = file.strings.map(ModelPrices.baseName)
            var day = 0
            for call in file.calls where seen.insert(call.id).inserted {
                guard call.time >= first else { continue }
                while day > 0, call.time < starts[day] { day -= 1 }
                while day + 1 < starts.count, call.time >= starts[day + 1] { day += 1 }
                let name = names[Int(call.model)]
                if prices[name] == nil { prices[name] = .some(ModelPrices.of(name)) }
                days[day].models[Model(provider: file.provider, id: name), default: UsageAmount()]
                    .add(call, cost: (prices[name] ?? nil)?.cost(of: call))
            }
        }
        caches = SessionCache.recent(index, now: now)
    }

    /// Every model of these days added up
    static func total(of days: [Day]) -> [Model: UsageAmount] {
        days.reduce(into: [:]) { total, day in
            total.merge(day.models) { $0 + $1 }
        }
    }
}

/// Whether the next message of a session finds the whole conversation still in the model's cache.
///
/// Claude keeps it for an hour after the last reply, or 5 minutes, and the logs say which. A message in that
/// time reads it at a small part of the price. After it everything is sent and written to the cache again.
nonisolated struct SessionCache: Identifiable, Sendable {
    var id: String
    var provider: ProviderType
    var title: String
    var project: String
    var lastReply: Date
    /// When it runs out. nil for Codex: OpenAI decides that and tells nobody.
    var expires: Date?
    /// The conversation as last sent, which is what has to be read again
    var tokens: Int
    /// The part of it that came from the cache
    var share: Double

    func isWarm(now: Date = Date()) -> Bool { expires.map { $0 > now } ?? false }

    /// As long as the 5 hour limit: an older session is rarely gone on with
    private static let recentFor: TimeInterval = 5 * 3600

    static func recent(_ index: UsageLogIndex, now: Date = Date()) -> [SessionCache] {
        let since = now.timeIntervalSince1970 - recentFor
        var resolver = ProjectResolver()
        var sessions: [String: SessionCache] = [:]
        // A subagent has a cache of its own, and nobody writes to it again
        for file in index.files where !file.isSubagent {
            guard let last = file.calls.last, last.time >= since, last.prompt > 0,
                  // Compacted since: what is sent next is a short summary, not this
                  !file.tools.contains(where: { $0.kind == .compact && $0.time >= last.time }) else { continue }
            let id = file.session.isEmpty ? file.path : file.session
            let time = Date(timeIntervalSince1970: last.time)
            if let known = sessions[id], known.lastReply >= time { continue }
            let project = ProjectResolver.name(resolver.project(of: file.folder))
            let title = [index.codexTitles[file.session], file.title, file.firstPrompt].compactMap { $0 }.first { !$0.isEmpty }
            sessions[id] = SessionCache(
                id: id, provider: file.provider, title: title ?? project, project: project, lastReply: time,
                expires: file.provider == .claude ? time.addingTimeInterval(lifetime(file.calls)) : nil,
                tokens: last.prompt, share: Double(last.cacheRead) / Double(last.prompt))
        }
        return sessions.values.sorted { ($0.lastReply, $0.id) > ($1.lastReply, $1.id) }
    }

    /// A reply that only read from the cache keeps it as long as it was written for. With both kinds in one
    /// reply the short one counts, since that part is gone first.
    private static func lifetime(_ calls: [UsageCall]) -> TimeInterval {
        guard let written = calls.last(where: { $0.cacheWrite5m > 0 || $0.cacheWrite1h > 0 }) else { return 300 }
        return written.cacheWrite5m > 0 ? 300 : 3600
    }
}
