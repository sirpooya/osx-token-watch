//
//  InsightsNotes.swift
//  TokenWatch
//
//  The grade and the short notes of the Results page.
//

import Foundation

/// Something that stands out. Only what is worth a look, never that all is well.
nonisolated enum InsightsNote: Equatable {
    /// Today against the usual day of this weekday
    case busyToday(times: Double, weekday: Int)
    /// One session made this part of everything
    case bigSession(title: String, share: Double)
    case littleCache(share: Double)
    case oftenEditedAgain(share: Double)
    /// Simple work on the big models, and the same tokens on a smaller one
    case simpleWork(cost: Double, cheaper: Double, models: [String])
}

nonisolated extension InsightsReport {
    /// Part of the usage spent on going back to an edit after a check
    var redoneShare: Double { work.redone / max(total.cost, .leastNonzeroMagnitude) }

    /// Right first time counts most, then the cache, then how little was done again. Nil without edits.
    var grade: String? {
        guard work.edited > 0, total.cost > 0 else { return nil }
        let first = Double(work.firstTry) / Double(work.edited)
        let score = 100 * (0.45 * first + 0.30 * total.cacheShare + 0.25 * (1 - min(1, redoneShare * 4)))
        return [(93, "A+"), (85, "A"), (75, "B"), (65, "C"), (55, "D")].first { score >= $0.0 }?.1 ?? "F"
    }

    /// `history` is the longest report there is, for what is usual
    func notes(history: InsightsReport?, now: Date = Date(), calendar: Calendar = .current) -> [InsightsNote] {
        var notes: [InsightsNote] = []
        if let days = history?.days {
            var costs: [Date: Double] = [:]
            for day in days { costs[calendar.startOfDay(for: day.date), default: 0] += day.cost }
            let today = calendar.startOfDay(for: now)
            let weekday = calendar.component(.weekday, from: now)
            let same = costs.filter { $0.key != today && calendar.component(.weekday, from: $0.key) == weekday }.values
            let usual = same.reduce(0, +) / Double(max(1, same.count))
            if same.count >= 2, usual > 0, let spent = costs[today], spent > usual * 1.8 {
                notes.append(.busyToday(times: spent / usual, weekday: weekday))
            }
        }
        if let first = sessions.first, sessions.count >= 5, first.amount.cost > total.cost * 0.15 {
            notes.append(.bigSession(title: first.title, share: first.amount.cost / total.cost))
        }
        if total.cost > 1, total.cacheShare < 0.8 { notes.append(.littleCache(share: total.cacheShare)) }
        if work.edited >= 10, Double(work.firstTry) < Double(work.edited) * 0.6 {
            notes.append(.oftenEditedAgain(share: 1 - Double(work.firstTry) / Double(work.edited)))
        }
        if simple.cost - simple.cheaper > max(1, total.cost * 0.02) {
            notes.append(.simpleWork(cost: simple.cost, cheaper: simple.cheaper, models: simple.models.sorted().map(ModelPrices.displayName)))
        }
        return notes
    }
}

/// What stands out in one session
nonisolated enum SessionVerdict: Equatable {
    /// Number of the prompt, from 1
    case onePrompt(number: Int, cost: Double, share: Double)
    /// Reading everything said so far again with every reply
    case rereading(cost: Double, share: Double)
}

nonisolated extension UsageSession {
    var verdict: SessionVerdict? {
        let cost = amount.cost
        guard cost > 0 else { return nil }
        let prompts = prompts
        if prompts.count > 2, let top = prompts.indices.max(by: { prompts[$0].cost < prompts[$1].cost }), prompts[top].cost >= cost * 0.4 {
            return .onePrompt(number: top + 1, cost: prompts[top].cost, share: prompts[top].cost / cost)
        }
        if replies >= 20, amount.parts.cacheRead >= cost * 0.5 {
            return .rereading(cost: amount.parts.cacheRead, share: amount.parts.cacheRead / cost)
        }
        return nil
    }
}
