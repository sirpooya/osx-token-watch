//
//  UsageHistory.swift
//  TokenWatch
//
//  What the app remembers about the limits, because the service only ever reports the present.
//

import Foundation

/// How full one Claude account's limits were at one moment, in percent
struct UsageSnapshot: Codable, Equatable {
    var timestamp: Date
    var sessionPercentage: Double?
    var weeklyPercentage: Double?
    /// The weekly limits of single models, by the name the service gives them
    var modelPercentages: [String: Double]
    /// `Account.historyKey`. Missing in samples from before several accounts could be on show.
    var account: String?
}

/// What the API Console had billed at one moment, in the currency's smallest unit
struct BillingSnapshot: Codable, Equatable {
    var timestamp: Date
    var spendCents: Int
    var currency: String
}

/// The history file, oldest first
struct UsageHistoryData: Codable, Equatable {
    var usage: [UsageSnapshot] = []
    var billing: [BillingSnapshot] = []
}
