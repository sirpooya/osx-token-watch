//
//  MenuBarPreviewCard.swift
//  TokenWatch
//

import SwiftUI

/// The enlarged live menu bar preview at the top of the General tab.
///
/// Draws through the real `MenuBarIconRenderer`, so colour mode, compact mode, remaining, the time
/// marker and the ticked limits all show here the moment they change.
struct MenuBarPreviewCard: View {
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var tools = ToolsStore.shared
    @Environment(\.accessibilityReduceMotion) private var isStill

    /// The last real fetches, only to know which limits these accounts have. Claude's is the usage
    /// cache `DataRefreshManager` already keeps; Codex has no cache, so just its limit names.
    @AppStorage("cachedClaudeUsage") private var cachedClaudeUsage: Data?
    @AppStorage("codex.availableLimits") private var codexLimits: String?

    static func recordAvailableCodexLimits(_ data: CodexUsageData) {
        var types: [LimitType] = []
        // A limit at 0% is left out: Smart does not draw it in the menu bar either
        func isUsed(_ percentage: Double?) -> Bool { Int(percentage ?? 0) > 0 }
        if isUsed(data.primary?.percentage) { types.append(.codexPrimary) }
        if isUsed(data.secondary?.percentage) { types.append(.codexSecondary) }
        if data.extraUsage?.enabled == true, isUsed(data.extraUsage?.percentage) { types.append(.codexExtraUsage) }
        UserDefaults.standard.set(types.map(\.rawValue).joined(separator: ","), forKey: "codex.availableLimits")
    }

    /// How much bigger than the real menu bar item it is drawn
    private static let zoom: CGFloat = 1.12
    /// Pixels per point of the drawing. A whole number well above the screen's, and scaled down once at the end: drawn at
    /// the final size, every ring landed on fractions of a pixel and was resampled twice, which made it soft.
    private static let pixelScale: CGFloat = 8

    var body: some View {
        let icon = makeIcon(), mark = makeMark(), gap: CGFloat = 3
        // Always leaves room for the mark, so the rings keep their size when it comes and goes
        let zoom = min(Self.zoom, Self.maxWidth / (icon.size.width + gap + mark.size.width))

        HStack(spacing: 0) {
            if settings.showServiceStatus {
                drawing(mark, zoom)
                    .padding(.trailing, gap * zoom)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
            drawing(icon, zoom)
        }
            .animation(isStill ? nil : .spring(response: 0.38, dampingFraction: 0.62), value: settings.showServiceStatus)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .previewOutline()
            .accessibilityHidden(true)
    }

    /// The column less 16 on both sides
    private static let maxWidth: CGFloat = 348

    private func drawing(_ image: NSImage, _ zoom: CGFloat) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: image.size.width * zoom, height: image.size.height * zoom)
    }

    private func makeMark() -> NSImage {
        IconCanvas.withPixelScale(Self.pixelScale) {
            MenuBarIconRenderer(settings: settings).statusMark(isMonochrome: settings.iconStyleMode == .monochrome)
        }
    }

    private func makeIcon() -> NSImage {
        IconCanvas.withPixelScale(Self.pixelScale) {
            let renderer = MenuBarIconRenderer(settings: settings)
            return renderer.createIcon(
                usageData: claudeSample,
                codexUsageData: codexSample,
                extras: extraSamples,
                tools: toolSamples,
                hasUpdate: false,
                button: nil
            )
        }
    }

    /// The made-up figure each limit is drawn with. Spread across the Usage ramp's three steps: one
    /// shared figure would paint every ring the same colour in that mode and show nothing.
    /// `LimitTypeGlyph` reads these too, so a limit has the same colour in the list as up here.
    static func samplePercentage(for type: LimitType) -> Double {
        switch type {
        case .fiveHour: return 42
        case .sevenDay: return 78
        case .opusWeekly: return 93
        case .sonnetWeekly: return 24
        case .extraUsage: return 35
        case .codexPrimary: return 56
        case .codexSecondary: return 93
        case .codexExtraUsage: return 35
        }
    }

    // Smart shows what the accounts really have and have used, so its sample is cut down to that: a made-up account
    // with every limit drew rings that would never be in the menu bar. Custom draws whatever is
    // ticked. Before the first fetch nothing is known, and everything is drawn.

    private var claudeSample: UsageData? {
        let isSmart = settings.displayMode(of: .claude) == .smart
        if settings.isSwitchedOff(.claude) || settings.accounts.isEmpty { return nil }
        let real = isSmart
            ? cachedClaudeUsage.flatMap { try? JSONDecoder().decode(UsageData.self, from: $0) }
            : nil

        func isShown(_ percentage: (UsageData) -> Double?) -> Bool {
            guard let real else { return true }
            return percentage(real).map { !settings.isLeftOutOfMenuBar(percentage: $0, of: .claude) } ?? false
        }
        func sample(_ type: LimitType, resetsIn seconds: TimeInterval, isShown: Bool) -> UsageData.LimitData? {
            guard isShown else { return nil }
            return .init(percentage: Self.samplePercentage(for: type), resetsAt: Date().addingTimeInterval(seconds))
        }

        return UsageData(
            fiveHour: sample(.fiveHour, resetsIn: 3600 * 2, isShown: isShown { $0.fiveHour?.percentage }),
            sevenDay: sample(.sevenDay, resetsIn: 86400 * 3, isShown: isShown { $0.sevenDay?.percentage }),
            opus: sample(.opusWeekly, resetsIn: 86400 * 3, isShown: isShown { $0.opus?.percentage }),
            sonnet: sample(.sonnetWeekly, resetsIn: 86400 * 3, isShown: isShown { $0.sonnet?.percentage }),
            extraUsage: ExtraUsageData(
                enabled: isShown { $0.extraUsage?.enabled == true ? $0.extraUsage?.percentage : nil },
                used: Self.samplePercentage(for: .extraUsage), limit: 100, currency: "USD"
            )
        )
    }

    /// The other accounts on show, with the same limits and the figures turned down a little so that
    /// two accounts do not look like one drawn twice
    private var extraSamples: [AccountUsage] {
        func lower(_ limit: UsageData.LimitData?) -> UsageData.LimitData? {
            limit.map { .init(percentage: ($0.percentage * 0.7).rounded(), resetsAt: $0.resetsAt) }
        }
        func lower(_ limit: CodexUsageData.LimitData?) -> CodexUsageData.LimitData? {
            limit.map { .init(percentage: ($0.percentage * 0.7).rounded(), resetsAt: $0.resetsAt) }
        }
        let claude = claudeSample.map {
            UsageData(fiveHour: lower($0.fiveHour), sevenDay: lower($0.sevenDay), opus: lower($0.opus), sonnet: lower($0.sonnet), extraUsage: $0.extraUsage)
        }
        let codex = codexSample.map {
            CodexUsageData(primary: lower($0.primary), secondary: lower($0.secondary), extraUsage: $0.extraUsage)
        }
        return settings.shownClaudeAccounts.filter { $0.id != settings.currentAccount?.id }.map { AccountUsage(account: $0, claude: claude) }
            + settings.shownCodexAccounts.filter { $0.id != settings.currentCodexAccount?.id }.map { AccountUsage(account: $0, codex: codex) }
    }

    private var toolSamples: [[ToolLimit]] {
        tools.tracked.flatMap(tools.sources).map { source in
            let tool = source.tool
            let real = tools.states[source]?.usage?.limits ?? []
            // Turned down a little like the other accounts above
            let scale = source == tools.sources(of: tool).first ? 1 : 0.7
            return tools.kinds(of: tool).filter { kind in
                if settings.displayMode(of: .tool(tool)) == .custom { return !tools.hidden.contains(kind) }
                return real.first { $0.kind == kind }.map { !settings.isLeftOutOfMenuBar(percentage: $0.percentage, of: .tool(tool)) } ?? true
            }
            .map { ToolLimit(kind: $0, percentage: ($0.samplePercentage * scale).rounded(), resetsAt: Date().addingTimeInterval(86400 * 2), window: 86400 * 7) }
        }
        .filter { !$0.isEmpty }
    }

    private var codexSample: CodexUsageData? {
        guard !settings.shownCodexAccounts.isEmpty else { return nil }
        let known = settings.displayMode(of: .codex) == .smart ? codexLimits?.split(separator: ",").map(String.init) : nil

        func sample(_ type: LimitType, resetsIn seconds: TimeInterval) -> CodexUsageData.LimitData? {
            guard known?.contains(type.rawValue) ?? true else { return nil }
            return .init(percentage: Self.samplePercentage(for: type), resetsAt: Date().addingTimeInterval(seconds))
        }

        return CodexUsageData(
            primary: sample(.codexPrimary, resetsIn: 3600 * 3),
            secondary: sample(.codexSecondary, resetsIn: 86400 * 2),
            extraUsage: nil
        )
    }
}
