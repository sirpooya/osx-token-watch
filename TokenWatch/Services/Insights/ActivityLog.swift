//
//  ActivityLog.swift
//  TokenWatch
//

import Foundation

/// Tokens per day for a year. Kept apart from `UsageLogIndex`, because the session files a day was
/// counted from are deleted long before the year is over.
nonisolated struct ActivityLog: Codable, Equatable {
    static let weeks = 53

    /// "2026-12-23", then the provider
    private(set) var days: [String: [String: Int]] = [:]

    // MARK: - Collecting

    /// Takes what the index knows. A day only ever goes up: a lower count means that some of its
    /// files are gone.
    mutating func merge(_ index: UsageLogIndex, now: Date = Date(), calendar: Calendar = .current) {
        var counted: [String: [String: Int]] = [:]
        var seen = Set<UInt64>()
        // One midnight per day is looked up, not one per reply
        var dayStart = 0.0
        var dayEnd = 0.0
        var key = ""
        for file in index.files {
            let provider = file.provider.rawValue
            for call in file.calls where seen.insert(call.id).inserted {
                if call.time < dayStart || call.time >= dayEnd {
                    let date = Date(timeIntervalSince1970: call.time)
                    let day = calendar.dateInterval(of: .day, for: date)
                    dayStart = day?.start.timeIntervalSince1970 ?? call.time
                    dayEnd = day?.end.timeIntervalSince1970 ?? call.time
                    key = Self.key(date, calendar)
                }
                counted[key, default: [:]][provider, default: 0] += Int(call.input) + Int(call.output)
                    + Int(call.cacheRead) + Int(call.cacheWrite5m) + Int(call.cacheWrite1h)
            }
        }
        for (day, tokens) in counted {
            days[day, default: [:]].merge(tokens) { max($0, $1) }
        }
        let oldest = Self.key(now.addingTimeInterval(-Double(Self.weeks * 7) * 86_400), calendar)
        days = days.filter { $0.key >= oldest }
    }

    private static func key(_ date: Date, _ calendar: Calendar) -> String {
        // Always the western calendar, whichever one the Mac shows
        var western = Calendar(identifier: .gregorian)
        western.timeZone = calendar.timeZone
        let parts = western.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: - Showing

    struct Day: Equatable {
        var date: Date
        var tokens: [ProviderType: Int]
        /// 0 for nothing, then 1 to 4
        var level = 0

        var total: Int { tokens.values.reduce(0, +) }
    }

    struct Week: Identifiable, Equatable {
        var id: Date { start }
        var start: Date
        /// The last week ends today
        var days: [Day]
        /// How much of the busiest week this one is, 0 to 7
        var height = 0

        var tokens: [ProviderType: Int] {
            days.reduce(into: [:]) { $0.merge($1.tokens, uniquingKeysWith: +) }
        }
        var total: Int { days.reduce(0) { $0 + $1.total } }
    }

    /// Days with any use, and how many of them are in a row up to now
    static func active(in weeks: [Week]) -> (days: Int, streak: Int) {
        let days = weeks.flatMap(\.days).map { $0.total > 0 }
        // Today is not over yet, so it does not break a streak
        let past = days.last == false ? days.dropLast() : days[...]
        return (days.filter { $0 }.count, past.reversed().prefix { $0 }.count)
    }

    /// The last year in whole weeks, oldest first
    func year(now: Date = Date(), calendar: Calendar = .current) -> [Week] {
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        var weeks = (0..<Self.weeks).reversed().compactMap { back -> Week? in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: thisWeek) else { return nil }
            let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }.filter { $0 <= now }
            return Week(start: start, days: days.map { date in
                var tokens: [ProviderType: Int] = [:]
                for (provider, count) in self.days[Self.key(date, calendar)] ?? [:] {
                    if let provider = ProviderType(rawValue: provider) { tokens[provider] = count }
                }
                return Day(date: date, tokens: tokens)
            })
        }

        // Levels by rank and not by share of the busiest day, or one huge day leaves all the others pale
        let ranked = weeks.flatMap(\.days).map(\.total).filter { $0 > 0 }.sorted()
        let steps = [1, 2, 3].map { ranked.isEmpty ? 0 : ranked[ranked.count * $0 / 4] }
        let busiest = Double(weeks.map(\.total).max() ?? 0)
        for week in weeks.indices {
            for day in weeks[week].days.indices {
                let total = weeks[week].days[day].total
                if total > 0 { weeks[week].days[day].level = 1 + steps.filter { total > $0 }.count }
            }
            if busiest > 0 { weeks[week].height = Int((Double(weeks[week].total) / busiest * 7).rounded(.up)) }
        }
        return weeks
    }
}
