//
//  ToolLimitDisplay.swift
//  TokenWatch
//
//  How the limits of Cursor, Gemini and GitHub Copilot look: names, colours and the row in the panel.
//

import AppKit
import SwiftUI

extension Tool {
    /// The program whose login is used
    var loginName: String {
        switch self {
        case .cursor: return "Cursor"
        case .gemini: return DemoRun.isOn || GeminiClient().hasGeminiLogin ? "Gemini CLI" : "Antigravity"
        case .copilot: return "Copilot"
        }
    }
}

/// The brand mark. Cursor's and Copilot's are one colour, so they follow the text.
struct ToolMark: View {
    let tool: Tool
    let size: CGFloat

    var body: some View {
        Image(assetName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private var assetName: String {
        switch tool {
        case .cursor: return "CursorMark"
        case .gemini: return "GeminiMark"
        case .copilot: return "CopilotMark"
        }
    }
}

extension ToolLimit.Kind {
    var title: String {
        switch self {
        case .cursorPlan: return L.Tools.included
        case .cursorOnDemand: return L.DetailRow.extraUsage
        case .geminiPro: return L.Tools.daily("Pro")
        case .geminiFlash: return L.Tools.daily("Flash")
        case .geminiFiveHour: return L.DetailRow.fiveHour
        case .geminiWeekly: return L.DetailRow.sevenDay
        case .copilotPremium: return L.Tools.premium
        case .copilotChat: return "Chat"
        }
    }

    /// The name in the compact list
    var shortTitle: String {
        switch self {
        case .cursorPlan: return "Plan"
        case .cursorOnDemand: return L.Usage.extraUsageShort
        case .geminiPro: return "Pro"
        case .geminiFlash: return "Flash"
        case .geminiFiveHour: return L.Usage.fiveHourLimitShort
        case .geminiWeekly: return L.Usage.sevenDayLimitShort
        case .copilotPremium: return "Prem."
        case .copilotChat: return "Chat"
        }
    }

    /// The flat colour that names the limit in the Colorful theme. A tool's second limit is a lighter tone of its first.
    var identityColor: NSColor {
        let hex: Int
        switch self {
        case .cursorPlan: hex = 0x64748B
        case .cursorOnDemand: hex = 0x94A3B8
        case .geminiPro, .geminiFiveHour: hex = 0x4285F4
        case .geminiFlash, .geminiWeekly: hex = 0x7FB2FF
        case .copilotPremium: hex = 0x8957E5
        case .copilotChat: hex = 0xB794F6
        }
        return NSColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    /// Drawn as seven arcs, like every weekly limit
    var isWeekly: Bool { self == .geminiWeekly }

    /// The settings preview and the demo show these
    var samplePercentage: Double {
        switch self {
        case .cursorPlan: return 64
        case .cursorOnDemand: return 18
        case .geminiPro: return 81
        case .geminiFlash: return 27
        case .geminiFiveHour: return 38
        case .geminiWeekly: return 72
        case .copilotPremium: return 46
        case .copilotChat: return 12
        }
    }
}

extension ToolLimit {
    /// How much of the window has gone, turned around when the figures show what is left. nil without a window.
    var markerFraction: CGFloat? {
        guard UserSettings.shared.showTimeMarker else { return nil }
        return elapsedFraction
    }

    /// The same without asking the Show Time Marker setting: the detailed list always has the marker
    var elapsedFraction: CGFloat? {
        let settings = UserSettings.shared
        guard let window,
              let elapsed = UsagePaceCalculator.elapsedFraction(resetsAt: resetsAt, duration: window) else { return nil }
        return CGFloat(settings.showRemainingPercentage ? 1 - elapsed : elapsed)
    }
}

/// One limit in the panel, the same row as Claude's and Codex's
struct ToolLimitRow: View {
    let limit: ToolLimit
    let showRemainingMode: Bool
    let isRefreshing: Bool
    @ObservedObject private var settings = UserSettings.shared

    var body: some View {
        UsageLimitBarRow(
            title: limit.kind.title,
            shortTitle: limit.kind.shortTitle,
            percentage: limit.percentage,
            color: color,
            isRefreshing: isRefreshing,
            markerFraction: settings.limitListStyle == .detailed ? limit.elapsedFraction : limit.markerFraction,
            trackColor: level?.trackColor,
            trailing: { time },
            outlook: { UsageOutlook.make(used: limit.percentage, resetsAt: limit.resetsAt, window: limit.window) }
        )
    }

    private var level: UsagePaceStatus? {
        guard settings.iconStyleMode != .monochrome, settings.paceAwareBarColors else { return nil }
        return UsagePaceStatus.level(usedPercentage: limit.percentage)
    }

    private var color: Color {
        if settings.iconStyleMode == .monochrome { return UsageLimitBar.monochromeFill }
        return level?.color ?? Color(nsColor: limit.kind.identityColor)
    }

    private var time: String {
        guard limit.resetsAt != nil else { return "" }
        let data = UsageData.LimitData(percentage: limit.percentage, resetsAt: limit.resetsAt)
        guard showRemainingMode else { return data.formattedCompactResetDate }
        switch settings.limitListStyle {
        case .standard: return data.formattedCompactRemaining
        case .compact:  return data.formattedShortRemaining
        case .detailed: return data.formattedResetsInSentence
        }
    }
}
