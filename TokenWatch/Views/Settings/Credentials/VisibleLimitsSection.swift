//
//  VisibleLimitsSection.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI

/// Which limits of one provider are shown: the last section of its page. On is Smart, which works it out alone. Off is
/// Custom, with the limits to pick from.
struct VisibleLimitsSection: View {
    let provider: ProviderPage
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var tools = ToolsStore.shared

    var body: some View {
        let isCustom = settings.displayMode(of: provider) == .custom
        // The control is a row of the card, like everywhere in macOS, and not up beside a title
        AccountCard {
            SettingToggleRow(
                title: L.Provider.autoLimits,
                isOn: Binding { !isCustom } set: { settings.setDisplayMode($0 ? .smart : .custom, of: provider) }
            )
            .help(isCustom ? "" : L.Provider.smartHint)
            // As high as the rows of the first card on the page
            .frame(height: 20)

            if isCustom {
                SettingSectionDivider()
                VStack(spacing: 1) { rows }
                    // The rows' own highlight hangs into the card's inset, so the names line up with the card
                    .padding(.horizontal, -6)
                    .padding(.vertical, -4)
            }
        }
    }

    @ViewBuilder
    private var rows: some View {
        switch provider {
        case .claude: accountRows(.claude)
        case .codex: accountRows(.codex)
        case .tool(let tool):
            ForEach(tools.kinds(of: tool), id: \.self) { kind in
                LimitTypeRow(title: kind.title, glyph: ToolLimitGlyph(kind: kind), isSelected: !tools.hidden.contains(kind), isDisabled: false) {
                    tools.toggleVisible(kind)
                }
            }
        }
    }

    private func accountRows(_ provider: ProviderType) -> some View {
        ForEach(limitTypes(for: provider), id: \.self) { limitType in
            LimitTypeRow(
                title: limitType.groupedName,
                glyph: LimitTypeGlyph(limitType: limitType),
                isSelected: settings.customDisplayTypes.contains(limitType),
                isDisabled: shouldDisableCheckbox(for: limitType)
            ) {
                toggleLimitType(limitType)
            }
        }
    }

    /// Extra Usage goes last, after the windowed limits it is not one of. Sorted here rather than by
    /// reordering the enum, so the menu bar and popover order stay put.
    private func limitTypes(for provider: ProviderType) -> [LimitType] {
        let types = LimitType.allCases.filter { $0.provider == provider }
        let isExtra: (LimitType) -> Bool = { $0 == .extraUsage || $0 == .codexExtraUsage }
        return types.filter { !isExtra($0) } + types.filter(isExtra)
    }

    // MARK: - Display Options Helpers

    /// Decide whether a checkbox should be disabled
    private func shouldDisableCheckbox(for limitType: LimitType) -> Bool {
        #if DEBUG
        // In Debug mode, when "show every shape separately" is on, deselecting every limit is allowed
        if settings.debugShowAllShapesIndividually {
            return false
        }
        #endif

        // The last ring left anywhere stays on, or nothing would be shown at all
        let circularTypes: Set<LimitType> = [.fiveHour, .sevenDay, .codexPrimary, .codexSecondary]
        guard circularTypes.contains(limitType) else { return false }
        let ticked = settings.customDisplayTypes.intersection(circularTypes)
        let other: ProviderType = limitType.provider == .claude ? .codex : .claude
        let isOtherShown = !(other == .claude ? settings.shownClaudeAccounts : settings.shownCodexAccounts).isEmpty
        if isOtherShown, settings.displayMode(of: other.page) == .smart || ticked.contains(where: { $0.provider == other }) { return false }
        return ticked.filter { $0.provider == limitType.provider } == [limitType]
    }

    /// Toggle a limit type's selection
    private func toggleLimitType(_ limitType: LimitType) {
        if settings.customDisplayTypes.contains(limitType) {
            // Check whether it can be deselected
            if !shouldDisableCheckbox(for: limitType) {
                settings.customDisplayTypes.remove(limitType)
            }
        } else {
            settings.customDisplayTypes.insert(limitType)
        }
    }
}

// MARK: - Limit Type Row

/// One limit in a provider's list: its glyph and name, with a check at the trailing edge. The whole
/// row is the target. The mark sits apart from the glyph on purpose: a checkbox right next to a
/// coloured ring was two small shapes per line saying different things.
private struct LimitTypeRow<Glyph: View>: View {
    let title: String
    let glyph: Glyph
    let isSelected: Bool
    /// The last ring left on: it stays checked and cannot be switched off
    let isDisabled: Bool
    let onToggle: () -> Void

    @ObservedObject private var settings = UserSettings.shared
    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 6) {
                // The shape is the menu bar's ring, so it means nothing when the menu bar shows numbers
                if !settings.compactMenuBar {
                    glyph
                        .opacity(isSelected ? 1 : 0.45)
                }
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .lineLimit(1)
                    // Longer names in other languages shrink a little before they are cut
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundColor(isSelected ? .accentColor : .primary.opacity(0.18))
                    .opacity(isDisabled ? 0.45 : 1)
            }
            .padding(.horizontal, 6)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(isHovering && !isDisabled ? 0.05 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(isDisabled)
        .help(isDisabled ? L.DisplayOptions.circularIconConstraint : "")
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A limit's own shape in the colour its menu bar icon will have, so it follows Color By
struct LimitTypeGlyph: View {
    let limitType: LimitType

    @ObservedObject private var settings = UserSettings.shared

    var body: some View {
        Canvas { context, canvasSize in
            let path = IconShapePaths.pathForLimitType(limitType, in: CGRect(origin: .zero, size: canvasSize))
            context.stroke(path, with: .color(color), lineWidth: 1.8)
        }
        .frame(width: 16, height: 16)
    }

    private var color: Color {
        if settings.iconStyleMode == .monochrome { return .primary.opacity(0.75) }
        if settings.paceAwareBarColors {
            // The preview's figure for this limit, so the two always agree
            return UsagePaceStatus.level(usedPercentage: MenuBarPreviewCard.samplePercentage(for: limitType)).color
        }
        return Color(nsColor: categoryColor)
    }

    private var categoryColor: NSColor {
        let flat = UsageColorScheme.flatPercentage
        switch limitType {
        case .fiveHour: return UsageColorScheme.fiveHourColorAdaptive(flat)
        case .sevenDay: return UsageColorScheme.sevenDayColorAdaptive(flat)
        case .extraUsage: return UsageColorScheme.extraUsageColorAdaptive(flat)
        case .opusWeekly: return UsageColorScheme.opusWeeklyColorAdaptive(flat)
        case .sonnetWeekly: return UsageColorScheme.sonnetWeeklyColorAdaptive(flat)
        case .codexPrimary: return UsageColorScheme.codexPrimaryColorAdaptive(flat)
        case .codexSecondary: return UsageColorScheme.codexSecondaryColorAdaptive(flat)
        case .codexExtraUsage: return UsageColorScheme.codexExtraUsageColorAdaptive(flat)
        }
    }
}

/// The same for a limit of Cursor, Gemini or Copilot
private struct ToolLimitGlyph: View {
    let kind: ToolLimit.Kind

    @ObservedObject private var settings = UserSettings.shared

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let path = kind.isWeekly ? IconShapePaths.weekCirclePath(in: rect) : IconShapePaths.circlePath(in: rect)
            context.stroke(path, with: .color(color), lineWidth: 1.8)
        }
        .frame(width: 16, height: 16)
    }

    private var color: Color {
        if settings.iconStyleMode == .monochrome { return .primary.opacity(0.75) }
        if settings.paceAwareBarColors { return UsagePaceStatus.level(usedPercentage: kind.samplePercentage).color }
        return Color(nsColor: kind.identityColor)
    }
}
