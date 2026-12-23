//
//  MenuBarIconRenderer.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI
import AppKit

/// Menu bar icon renderer
/// Owns all icon drawing, in both color and monochrome mode
/// Extracted from MenuBarUI to separate responsibilities
class MenuBarIconRenderer {
    
    // MARK: - Settings Reference
    
    /// User settings instance
    private let settings: UserSettings
    /// Menu bar brand icon size
    private let providerBrandIconSize: CGFloat = 16
    /// Menu bar metric icon size
    private let metricIconSize: CGFloat = 18
    /// The services that are down and how far their mark has popped in, set by the menu bar. The settings preview draws its own.
    var marks: [ProviderType: CGFloat] = [:]
    
    // MARK: - Initialization
    
    init(settings: UserSettings = .shared) {
        self.settings = settings
    }
    
    // MARK: - Public API

    /// Create the menu bar icon
    /// - Parameters:
    ///   - usageData: Claude usage data
    ///   - codexUsageData: Codex usage data (nil means no Codex account)
    ///   - extras: the other accounts on show, empty when there is one per provider at most
    ///   - tools: the limits of Cursor, Gemini and Copilot, one group per tool
    ///   - hasUpdate: whether an update is available
    ///   - button: status item button (used to read the appearance mode)
    /// - Returns: the rendered icon image
    func createIcon(
        usageData: UsageData?,
        codexUsageData: CodexUsageData? = nil,
        extras: [AccountUsage] = [],
        tools: [[ToolLimit]] = [],
        hasUpdate: Bool,
        button: NSStatusBarButton?
    ) -> NSImage {
        // Decide between monochrome and color mode
        let isMonochrome: Bool
        if let data = usageData {
            let canUseColor = settings.canUseColoredTheme(usageData: data)
            let forceMonochrome = !canUseColor && settings.iconStyleMode != .monochrome
            isMonochrome = settings.iconStyleMode == .monochrome || forceMonochrome
        } else {
            isMonochrome = settings.iconStyleMode == .monochrome
        }

        var icon: NSImage

        let isReordered = settings.isCodexFirst && settings.iconDisplayMode == .percentageOnly
        if !extras.isEmpty || !tools.isEmpty || (isReordered && usageData != nil && codexUsageData != nil) {
            icon = createGroupedIcon(claude: usageData, codex: codexUsageData, extras: extras, tools: tools, isMonochrome: isMonochrome, button: button)
        } else if let codex = codexUsageData {
            // Path with Codex data
            let allTypes = settings.getActiveDisplayTypes(usageData: usageData, codexUsageData: codex)
            let codexTypes = allTypes.filter { $0.provider == .codex }

            if settings.isMultiProviderActive, let data = usageData {
                // Dual provider mode
                let claudeTypes = allTypes.filter { $0.provider == .claude }
                icon = createMultiProviderIcon(data: data, codex: codex, claudeTypes: claudeTypes, codexTypes: codexTypes, isMonochrome: isMonochrome, button: button)
            } else {
                // Codex only (no Claude account) or the degraded path
                icon = createCodexOnlyIcon(codex: codex, codexTypes: codexTypes, isMonochrome: isMonochrome, button: button)
            }
        } else {
            // Claude only path (the original logic)
            guard let data = usageData else {
                // Signed out, or nothing fetched yet: the app icon, never a made-up 0%
                let defaultIcon = createAppIcon(isMonochrome: isMonochrome)
                if hasUpdate { return addBadgeToImage(defaultIcon) }
                return defaultIcon
            }

            let activeTypes = settings.getActiveDisplayTypes(usageData: data)

            switch settings.iconDisplayMode {
            case .percentageOnly:
                icon = createCombinedPercentageIcon(data: data, types: activeTypes, isMonochrome: isMonochrome, button: button)
            case .iconOnly:
                icon = createAppIcon(isMonochrome: isMonochrome)
            case .both:
                icon = createCombinedIconWithAppIcon(data: data, types: activeTypes, isMonochrome: isMonochrome, button: button)
            case .none:
                icon = createMenuBarDividerIcon(isMonochrome: isMonochrome)
            }
        }

        if hasUpdate { icon = addBadgeToImage(icon) }
        return icon
    }

    // MARK: - Cursor, Gemini, Copilot

    private func createToolIcon(_ limit: ToolLimit, isMonochrome: Bool, button: NSStatusBarButton?) -> NSImage {
        let color: NSColor
        if settings.paceAwareBarColors {
            color = UsagePaceStatus.level(usedPercentage: limit.percentage).nsColor
        } else {
            color = UsageColorScheme.isDarkMode(for: button) ? limit.kind.identityColor.adjustedForDarkMode() : limit.kind.identityColor
        }
        if settings.compactMenuBar {
            return createCompactImage(percentage: limit.percentage, color: isMonochrome ? nil : color, markerFraction: limit.markerFraction, button: button)
        }
        let size = NSSize(width: metricIconSize, height: metricIconSize)
        if isMonochrome {
            return createCircleTemplateImage(percentage: limit.percentage, size: size, useSevenDayStyle: limit.kind.isWeekly, button: button, removeBackground: true, markerFraction: limit.markerFraction)
        }
        return createCircleImage(percentage: limit.percentage, size: size, colorOverride: color, useDashedStyle: limit.kind.isWeekly, button: button, removeBackground: settings.iconStyleMode == .colorTranslucent, markerFraction: limit.markerFraction)
    }

    // MARK: - Several Accounts

    /// Everything on show, one after another with a dot between, in the order of the Accounts list
    private func createGroupedIcon(
        claude: UsageData?,
        codex: CodexUsageData?,
        extras: [AccountUsage],
        tools: [[ToolLimit]],
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) -> NSImage {
        let claudeGroups = settings.shownClaudeAccounts.compactMap { account -> [NSImage]? in
            let data = account.id == settings.currentAccount?.id ? claude : extras.first { $0.id == account.id }?.claude
            return data.map { data in
                settings.getActiveDisplayTypes(usageData: data)
                    .filter { $0.provider == .claude }
                    .compactMap { createIconForType($0, data: data, isMonochrome: isMonochrome, button: button) }
            }
        }
        let codexGroups = settings.shownCodexAccounts.compactMap { account -> [NSImage]? in
            let data = account.id == settings.currentCodexAccount?.id ? codex : extras.first { $0.id == account.id }?.codex
            return data.map { data in
                let types = settings.getActiveDisplayTypes(usageData: nil, codexUsageData: data).filter { $0.provider == .codex }
                return buildCodexIcons(codex: data, types: types, isMonochrome: isMonochrome, button: button)
            }
        }

        // The mark goes before a provider's first account, like the line in the panel: it is about the service and
        // not about one login
        let claudeIcons = marked(claudeGroups.filter { !$0.isEmpty }.map(stackedColumns), .claude)
        let codexIcons = marked(codexGroups.filter { !$0.isEmpty }.map(stackedColumns), .codex)
        let groups = settings.providerOrder.flatMap { provider -> [[NSImage]] in
            switch provider {
            case .claude: return claudeIcons
            case .codex: return codexIcons
            case .tool(let tool):
                return tools.filter { $0.first?.kind.tool == tool }
                    .map { stackedColumns($0.map { createToolIcon($0, isMonochrome: isMonochrome, button: button) }) }
            }
        }
        guard !groups.isEmpty else { return createAppIcon(isMonochrome: isMonochrome) }

        var icons: [NSImage] = []
        // Only tools have figures, so there is no group of the service to put its mark before
        if claudeIcons.isEmpty, codexIcons.isEmpty, let amount = marks.values.max() {
            icons.append(statusMark(amount: amount, isMonochrome: isMonochrome))
        }
        for group in groups {
            if !icons.isEmpty {
                icons.append(createMenuBarDotSeparatorIcon(isMonochrome: isMonochrome, button: button))
            }
            icons.append(contentsOf: group)
        }

        let combined = combineIcons(icons, spacing: figureSpacing(2.0), height: metricIconSize)
        combined.isTemplate = isMonochrome
        return combined
    }

    // MARK: - Multi-Provider Icon Creation

    /// Dual provider icon: [Claude brand] + [Claude metrics] + [divider] + [Codex metrics]
    private func createMultiProviderIcon(
        data: UsageData,
        codex: CodexUsageData,
        claudeTypes: [LimitType],
        codexTypes: [LimitType],
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) -> NSImage {
        var icons: [NSImage] = []

        switch settings.iconDisplayMode {
        case .iconOnly:
            let iconName = isMonochrome ? "AppIconReverse" : "AppIcon"
            if let copy = ImageHelper.createSquareIcon(named: iconName, size: providerBrandIconSize, isTemplate: isMonochrome) {
                icons.append(copy)
            }

        case .percentageOnly, .both:
            // Claude part
            let claudeIcons = marked(stackedColumns(claudeTypes.compactMap { createIconForType($0, data: data, isMonochrome: isMonochrome, button: button) }), .claude)
            if !claudeIcons.isEmpty {
                if settings.iconDisplayMode == .both {
                    let iconName = isMonochrome ? "AppIconReverse" : "AppIcon"
                    if let copy = ImageHelper.createSquareIcon(named: iconName, size: providerBrandIconSize, isTemplate: isMonochrome) {
                        icons.append(copy)
                    }
                }
                icons.append(contentsOf: claudeIcons)
            }

            // Codex part
            let codexIcons = marked(stackedColumns(buildCodexIcons(codex: codex, types: codexTypes, isMonochrome: isMonochrome, button: button)), .codex)
            if !codexIcons.isEmpty {
                // With Claude's rings in front, a dot alone separates the groups in both
                // modes; the Codex brand icon only appears when it would otherwise lead the bar.
                if !claudeIcons.isEmpty {
                    icons.append(createMenuBarDotSeparatorIcon(isMonochrome: isMonochrome, button: button))
                } else if settings.iconDisplayMode == .both,
                   let brand = createProviderBrandIcon(.codex, isMonochrome: isMonochrome, size: providerBrandIconSize) {
                    icons.append(brand)
                }
                icons.append(contentsOf: codexIcons)
            }

        case .none:
            // No icon shown: draw only a light separator, keeping a clickable status item anchor
            icons.append(createMenuBarDividerIcon(isMonochrome: isMonochrome))
        }

        let combined = icons.isEmpty ? createAppIcon(isMonochrome: isMonochrome) : combineIcons(icons, spacing: figureSpacing(2.0), height: metricIconSize)
        combined.isTemplate = isMonochrome
        return combined
    }

    /// Codex only icon (when there is no Claude account)
    private func createCodexOnlyIcon(
        codex: CodexUsageData,
        codexTypes: [LimitType],
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) -> NSImage {
        switch settings.iconDisplayMode {
        case .none:
            return createMenuBarDividerIcon(isMonochrome: isMonochrome)

        case .iconOnly:
            return createProviderBrandIcon(.codex, isMonochrome: isMonochrome, size: providerBrandIconSize) ?? createSimpleCircleIcon()

        case .percentageOnly, .both:
            var icons: [NSImage] = []
            if settings.iconDisplayMode == .both,
               let brand = createProviderBrandIcon(.codex, isMonochrome: isMonochrome, size: providerBrandIconSize) {
                icons.append(brand)
            }
            icons.append(contentsOf: marked(stackedColumns(buildCodexIcons(codex: codex, types: codexTypes, isMonochrome: isMonochrome, button: button)), .codex))
            if icons.isEmpty { return createAppIcon(isMonochrome: isMonochrome) }
            let combined = icons.count == 1 ? icons[0] : combineIcons(icons, spacing: figureSpacing(3.0), height: metricIconSize)
            combined.isTemplate = isMonochrome
            return combined
        }
    }

    /// Build the list of Codex metric icons
    private func buildCodexIcons(codex: CodexUsageData, types: [LimitType], isMonochrome: Bool, button: NSStatusBarButton?) -> [NSImage] {
        let showPlaceholder = settings.displayMode(of: .codex) == .custom
        return types.compactMap { type -> NSImage? in
            switch type {
            case .codexPrimary:
                let percentage = codex.primary?.percentage ?? (showPlaceholder ? 0 : nil)
                return percentage.flatMap { createCodexIcon(type: type, percentage: $0, isMonochrome: isMonochrome, button: button, resetsAt: codex.primary?.resetsAt) }
            case .codexSecondary:
                let percentage = codex.secondary?.percentage ?? (showPlaceholder ? 0 : nil)
                return percentage.flatMap { createCodexIcon(type: type, percentage: $0, isMonochrome: isMonochrome, button: button, resetsAt: codex.secondary?.resetsAt) }
            case .codexExtraUsage:
                let percentage: Double?
                if let extra = codex.extraUsage, extra.enabled {
                    percentage = extra.percentage
                } else if showPlaceholder {
                    percentage = 0
                } else {
                    percentage = nil
                }
                return percentage.flatMap { createCodexIcon(type: type, percentage: $0, isMonochrome: isMonochrome, button: button) }
            default:
                return nil
            }
        }
    }

    /// Create a provider brand icon (visual grouping for multi provider mode)
    private func createProviderBrandIcon(_ provider: ProviderType, isMonochrome: Bool, size: CGFloat = 14) -> NSImage? {
        switch provider {
        case .claude:
            let iconName = isMonochrome ? "AppIconReverse" : "AppIcon"
            return ImageHelper.createSquareIcon(named: iconName, size: size, isTemplate: isMonochrome)
        case .codex:
            return ImageHelper.createSquareIcon(named: "CodexMark", size: size, isTemplate: isMonochrome)
        }
    }

    /// The app icon on its own: what the menu bar shows whenever there is no figure to draw
    private func createAppIcon(isMonochrome: Bool) -> NSImage {
        let icon = createProviderBrandIcon(.claude, isMonochrome: isMonochrome, size: providerBrandIconSize) ?? createSimpleCircleIcon()
        // No groups to put it before, so the icon stands for both services
        guard let amount = marks.values.max() else { return icon }
        let combined = combineIcons([statusMark(amount: amount, isMonochrome: isMonochrome), icon], spacing: 3, height: metricIconSize)
        combined.isTemplate = isMonochrome
        return combined
    }

    // MARK: - Service Status Mark

    /// Puts the mark before a provider's figures. It is about the whole service, so it never sits on a ring:
    /// there it read as a problem with that one limit.
    private func marked(_ icons: [NSImage], _ provider: ProviderType) -> [NSImage] {
        guard let amount = marks[provider], let first = icons.first else { return icons }
        return [statusMark(amount: amount, isMonochrome: first.isTemplate)] + icons
    }

    private func marked(_ groups: [[NSImage]], _ provider: ProviderType) -> [[NSImage]] {
        guard let first = groups.first else { return groups }
        return [marked(first, provider)] + groups.dropFirst()
    }

    /// A red warning triangle: the service is down. One that is only slow is told in the panel, never here.
    func statusMark(amount: CGFloat = 1, isMonochrome: Bool) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return NSImage() }
        // Takes up only as much room as it is big, so the rings make way for it while it pops in
        let image = NSImage(size: NSSize(width: max(symbol.size.width * amount, 1), height: max(symbol.size.height * amount, 1)))
        image.lockIconFocus()
        let bounds = NSRect(origin: .zero, size: image.size)
        symbol.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: min(max(amount, 0), 1))
        (isMonochrome ? NSColor.black : .systemRed).setFill()
        bounds.fill(using: .sourceAtop)
        image.unlockIconFocus()
        image.isTemplate = isMonochrome
        return image
    }

    /// Create the percentage only composite icon
    private func createCombinedPercentageIcon(
        data: UsageData,
        types: [LimitType],
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) -> NSImage {
        guard !types.isEmpty else {
            return createAppIcon(isMonochrome: isMonochrome)
        }

        // Create an icon for each type
        let icons = marked(stackedColumns(types.compactMap { type in
            createIconForType(type, data: data, isMonochrome: isMonochrome, button: button)
        }), .claude)

        // Combine the icons
        if icons.isEmpty {
            return createAppIcon(isMonochrome: isMonochrome)
        } else if icons.count == 1 {
            return icons[0]
        } else {
            let combined = combineIcons(icons, spacing: figureSpacing(3.0), height: 18)
            combined.isTemplate = isMonochrome
            return combined
        }
    }

    /// Create the app icon plus percentage composite icon
    private func createCombinedIconWithAppIcon(
        data: UsageData,
        types: [LimitType],
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) -> NSImage {
        // Get the app icon (monochrome mode uses the reversed icon)
        let iconName = isMonochrome ? "AppIconReverse" : "AppIcon"
        guard let appIconCopy = ImageHelper.createSquareIcon(named: iconName, size: providerBrandIconSize, isTemplate: isMonochrome) else {
            return createCombinedPercentageIcon(data: data, types: types, isMonochrome: isMonochrome, button: button)
        }

        // Create the percentage icon
        let percentageIcons = marked(stackedColumns(types.compactMap { type in
            createIconForType(type, data: data, isMonochrome: isMonochrome, button: button)
        }), .claude)

        // Combine app icon and percentage icon
        var allIcons = [appIconCopy]
        allIcons.append(contentsOf: percentageIcons)

        let combined = combineIcons(allIcons, spacing: figureSpacing(3.0), height: metricIconSize)
        combined.isTemplate = isMonochrome
        return combined
    }
    
    // MARK: - Icon Drawing - Colored Mode

    /// The percentage the icon's *colour* escalates on: the projected end-of-window figure when
    /// pace-aware colours are on, and `flatPercentage` otherwise. The glyph and the sweep always
    /// stay on actual usage, so only the colour changes meaning, exactly as in the popover rows.
    ///
    /// Flat is the answer in Limit mode because the palette there names *which* limit this is and
    /// must not move with the figure. Do not send the real percentage back through here: that was
    /// the bug where a limit crossing 70% silently darkened its own identity colour.
    func colorPercentage(_ percentage: Double, resetsAt: Date?, type: LimitType) -> Double {
        guard settings.paceAwareBarColors else { return UsageColorScheme.flatPercentage }
        // Usage mode escalates on the figure itself, not on a projection, matching claude.ai.
        return percentage
    }

    /// The pace ramp colour for this limit's icon, or nil to leave the per-limit palette in charge.
    ///
    /// Same three steps and the same source as the popover bars (`UsagePaceStatus`), so a limit
    /// that is orange in the popover is orange in the menu bar. The glyph and the sweep stay on
    /// actual usage; only the colour changes meaning.
    func paceColor(_ percentage: Double, resetsAt: Date?, type: LimitType) -> NSColor? {
        guard settings.paceAwareBarColors else { return nil }
        return UsagePaceStatus.color(
            usedPercentage: percentage,
            resetsAt: resetsAt,
            type: type
        ).nsColor
    }

    /// Where the period tick belongs for this limit, or nil for no tick: the setting is off, the
    /// limit has no fixed window (the Extra Usage buckets), or there is no reset time to measure.
    /// Mirrored in remaining-percentage mode, because the sweep is mirrored too.
    func timeMarkerFraction(resetsAt: Date?, type: LimitType) -> CGFloat? {
        guard settings.showTimeMarker,
              let duration = UsagePaceCalculator.windowDuration(for: type),
              let elapsed = UsagePaceCalculator.elapsedFraction(resetsAt: resetsAt, duration: duration)
        else { return nil }
        return CGFloat(settings.showRemainingPercentage ? 1 - elapsed : elapsed)
    }

    /// The period tick on a ring icon: a short radial dash crossing the stroke where the window
    /// has got to. 12 o'clock is zero and it runs clockwise, matching the progress sweep.
    private func drawRingTimeMarker(
        center: NSPoint,
        radius: CGFloat,
        fraction: CGFloat,
        ringWidth: CGFloat,
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) {
        let clamped = min(max(fraction, 0), 1)
        // 12 o'clock is zero and it runs clockwise, matching the progress sweep
        let angle = (90 - Double(clamped) * 360) * .pi / 180
        let pointOnRing = NSPoint(x: center.x + radius * cos(angle),
                                  y: center.y + radius * sin(angle))
        // Shared with the shape icons so every tick looks identical
        ShapeIconRenderer.drawRadialTimeMarker(
            at: pointOnRing,
            center: center,
            strokeWidth: ringWidth,
            isMonochrome: isMonochrome,
            button: button
        )
    }

    private func createCircleImage(percentage: Double, size: NSSize, useSevenDayColor: Bool = false, colorOverride: NSColor? = nil, useDashedStyle: Bool = false, button: NSStatusBarButton?, removeBackground: Bool = false, markerFraction: CGFloat? = nil, colorPercentage: Double? = nil, paceColor: NSColor? = nil) -> NSImage {
        // Battery style display: the sweep and the glyph show remaining; the color stays keyed off used
        let displayPercentage = UsagePercentDisplay.displayPercentage(percentage)
        let image = NSImage(size: size)
        image.lockIconFocus()

        let center = NSPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - 2

        if !removeBackground {
            let backgroundCircle = NSBezierPath()
            backgroundCircle.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
            // Very faint backing plate that follows the menu bar appearance. A hardcoded translucent white looks gray and muddy on a light menu bar.
            UsageColorScheme.menuBarForeground(for: button).withAlphaComponent(0.10).setFill()
            backgroundCircle.fill()
        }

        UsageColorScheme.menuBarTrack(for: button).setStroke()
        // Weekly limits are seven arcs, one per day, which also tells them apart from the 5 hour circle
        let isWeekly = useSevenDayColor || useDashedStyle
        let backgroundPath = isWeekly
            ? ShapeIconRenderer.weekRingPath(center: center, radius: radius, fraction: 1)
            : NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        backgroundPath.lineWidth = 1.5
        backgroundPath.stroke()

        // Pace-aware colours escalate on the projection; the sweep and glyph stay on actual usage
        let escalationPercentage = colorPercentage ?? percentage
        let color: NSColor
        if let override = colorOverride {
            color = override
        } else if let pace = paceColor {
            // Pace-aware mode replaces the palette outright, the same priority the popover uses
            color = pace
        } else {
            color = useSevenDayColor
                ? UsageColorScheme.sevenDayColorAdaptive(escalationPercentage, for: button)
                : UsageColorScheme.fiveHourColorAdaptive(escalationPercentage, for: button)
        }
        color.setStroke()

        let progressPath = NSBezierPath()
        let lineWidth: CGFloat = 2.5

        // Compute the progress angle
        let baseAngle = CGFloat(displayPercentage) / 100.0 * 360
        let circumference = 2 * CGFloat.pi * radius  // Circumference
        let capAngle = (lineWidth / circumference) * 360  // Angle covered by the round cap overhang

        let progressAngle: CGFloat
        let startAngle: CGFloat

        if displayPercentage >= 100 {
            // 100%: use the full angle and a fixed start point, because .butt caps do not overhang
            progressAngle = baseAngle
            startAngle = 90
        } else {
            // 5 hour and 7 day limits: progressive subtraction with a fixed start point, for smooth growth
            // The subtracted angle grows linearly with the percentage, fully applied at 50%, so 50% to 100% is exact
            progressAngle = baseAngle - capAngle * min(1.0, CGFloat(displayPercentage / 50.0))
            startAngle = 90 - capAngle / 2 + 0.5
        }

        let endAngle = startAngle - progressAngle

        // One continuous sweep for every limit; only a weekly track is cut into days
        progressPath.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        // At 100% butt caps close the ring perfectly, every other value uses round caps
        progressPath.lineCapStyle = displayPercentage >= 100 ? .butt : .round
        progressPath.lineWidth = lineWidth
        progressPath.stroke()

        if let markerFraction {
            drawRingTimeMarker(center: center, radius: radius, fraction: markerFraction,
                               ringWidth: lineWidth, isMonochrome: false, button: button)
        }

        let fontSize: CGFloat = displayPercentage >= 100 ? size.width * 0.275 : size.width * 0.4
        let font = NSFont.systemFont(ofSize: fontSize, weight: displayPercentage >= 100 ? .bold : .semibold)
        let text = "\(Int(displayPercentage))"
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UsageColorScheme.menuBarForeground(for: button),
            .paragraphStyle: paragraphStyle
        ]
        let textSize = text.size(withAttributes: attrs)
        let textOrigin = NSPoint(x: center.x - textSize.width / 2, y: center.y - textSize.height / 2)
        text.draw(at: textOrigin, withAttributes: attrs)

        image.unlockIconFocus()
        return image
    }

    // MARK: - Icon Drawing - Template Mode

    private func createCircleTemplateImage(percentage: Double, size: NSSize, useSevenDayStyle: Bool = false, button: NSStatusBarButton? = nil, removeBackground: Bool = false, markerFraction: CGFloat? = nil) -> NSImage {
        // Battery style display: the sweep and the glyph show remaining
        let displayPercentage = UsagePercentDisplay.displayPercentage(percentage)
        let image = NSImage(size: size)
        image.lockIconFocus()

        let center = NSPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - 2

        NSColor.labelColor.withAlphaComponent(0.25).setStroke()
        // Weekly limits are seven arcs, one per day, which also tells them apart from the 5 hour circle
        let isWeekly = useSevenDayStyle
        let backgroundPath = isWeekly
            ? ShapeIconRenderer.weekRingPath(center: center, radius: radius, fraction: 1)
            : NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        backgroundPath.lineWidth = 1.5
        backgroundPath.stroke()

        NSColor.labelColor.setStroke()
        let progressPath = NSBezierPath()
        let lineWidth: CGFloat = 2.5

        // Compute the progress angle
        let baseAngle = CGFloat(displayPercentage) / 100.0 * 360
        let circumference = 2 * CGFloat.pi * radius  // Circumference
        let capAngle = (lineWidth / circumference) * 360  // Angle covered by the round cap overhang

        let progressAngle: CGFloat
        let startAngle: CGFloat

        if displayPercentage >= 100 {
            // 100%: use the full angle and a fixed start point, because .butt caps do not overhang
            progressAngle = baseAngle
            startAngle = 90
        } else {
            // Monochrome mode: progressive subtraction with a fixed start point, for smooth growth
            // The subtracted angle grows linearly with the percentage, fully applied at 50%, so 50% to 100% is exact
            progressAngle = baseAngle - capAngle * min(1.0, CGFloat(displayPercentage / 50.0))
            startAngle = 90 - capAngle / 2 + 0.5
        }

        let endAngle = startAngle - progressAngle

        // One continuous sweep for every limit; only a weekly track is cut into days
        progressPath.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        // At 100% butt caps close the ring perfectly, every other value uses round caps
        progressPath.lineCapStyle = displayPercentage >= 100 ? .butt : .round
        progressPath.lineWidth = lineWidth
        progressPath.stroke()

        if let markerFraction {
            drawRingTimeMarker(center: center, radius: radius, fraction: markerFraction,
                               ringWidth: lineWidth, isMonochrome: true, button: button)
        }

        let fontSize: CGFloat = displayPercentage >= 100 ? size.width * 0.275 : size.width * 0.4
        let font = NSFont.systemFont(ofSize: fontSize, weight: displayPercentage >= 100 ? .bold : .semibold)
        let text = "\(Int(displayPercentage))"
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: paragraphStyle]
        let textSize = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: center.x - textSize.width / 2, y: center.y - textSize.height / 2), withAttributes: attrs)

        image.unlockIconFocus()
        image.isTemplate = true
        return image
    }

    // MARK: - Utility Icons

    /// Create a simple circular icon (fallback)
    private func createSimpleCircleIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        image.lockIconFocus()

        let rect = NSRect(x: 3, y: 3, width: 12, height: 12)
        let path = NSBezierPath(ovalIn: rect)

        NSColor.labelColor.setStroke()
        path.lineWidth = 2.0
        path.stroke()

        image.unlockIconFocus()
        image.isTemplate = true
        return image
    }

    /// Add a badge (small red dot) on top of an icon
    private func addBadgeToImage(_ baseImage: NSImage) -> NSImage {
        let size = baseImage.size
        let expandedSize = NSSize(width: size.width + 2.5, height: size.height + 2.5)
        let badgedImage = NSImage(size: expandedSize)

        badgedImage.lockIconFocus()
        baseImage.draw(in: NSRect(origin: .zero, size: size))

        let badgeRadius: CGFloat = 2.0
        let badgeDiameter = badgeRadius * 2
        let badgeX = expandedSize.width - badgeDiameter - 1.5
        let badgeY = expandedSize.height - badgeDiameter - 1.5
        let badgeRect = NSRect(x: badgeX, y: badgeY, width: badgeDiameter, height: badgeDiameter)

        NSGraphicsContext.saveGraphicsState()
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: badgeRect).fill()
        NSGraphicsContext.restoreGraphicsState()

        badgedImage.unlockIconFocus()
        badgedImage.isTemplate = baseImage.isTemplate

        return badgedImage
    }

    // MARK: - Icon Combination Methods (v2.0)

    /// Combine several icons into a single image
    /// - Parameters:
    ///   - icons: the icons to combine
    ///   - spacing: spacing between icons
    ///   - height: uniform height (18 by default)
    /// - Returns: the combined icon
    private func combineIcons(_ icons: [NSImage], spacing: CGFloat = 3.0, height: CGFloat = 18) -> NSImage {
        guard !icons.isEmpty else {
            return createSimpleCircleIcon()
        }

        // Compute the total width
        let totalWidth = icons.reduce(0) { $0 + $1.size.width } + CGFloat(icons.count - 1) * spacing
        let size = NSSize(width: totalWidth, height: height)

        let image = NSImage(size: size)
        image.lockIconFocus()

        var currentX: CGFloat = 0
        for icon in icons {
            let y = (height - icon.size.height) / 2  // Vertically centered
            icon.draw(at: NSPoint(x: currentX, y: y),
                     from: NSRect(origin: .zero, size: icon.size),
                     operation: .sourceOver,
                     fraction: 1.0)
            currentX += icon.size.width + spacing
        }

        image.unlockIconFocus()
        return image
    }

    /// Create a single icon from the limit type and its data
    /// - Parameters:
    ///   - type: limit type
    ///   - data: usage data
    ///   - isMonochrome: whether monochrome mode is active
    ///   - button: status item button
    /// - Returns: icon image
    func createIconForType(
        _ type: LimitType,
        data: UsageData,
        isMonochrome: Bool,
        button: NSStatusBarButton?
    ) -> NSImage? {
        // The theme mode decides whether the background is removed
        // colorTranslucent: remove the background (see through)
        // colorWithBackground: keep the background (translucent white)
        let removeBackground = settings.iconStyleMode == .colorTranslucent

        // In custom mode show a placeholder icon (0%) even when the data is nil
        // In smart mode return nil when the data is nil
        let showPlaceholder = settings.displayMode(of: .claude) == .custom

        if let reading = claudeReading(type, data: data, showPlaceholder: showPlaceholder),
           settings.isLeftOutOfMenuBar(percentage: reading.percentage, of: .claude) { return nil }

        if settings.compactMenuBar {
            guard let reading = claudeReading(type, data: data, showPlaceholder: showPlaceholder) else { return nil }
            let color = isMonochrome ? nil : compactTextColor(type, percentage: reading.percentage, resetsAt: reading.resetsAt, button: button)
            return createCompactImage(percentage: reading.percentage, color: color, markerFraction: timeMarkerFraction(resetsAt: reading.resetsAt, type: type), button: button)
        }

        switch type {
        case .fiveHour:
            let percentage = data.fiveHour?.percentage ?? (showPlaceholder ? 0 : nil)
            guard let percentage = percentage else { return nil }
            let resetsAt = data.fiveHour?.resetsAt
            let marker = timeMarkerFraction(resetsAt: resetsAt, type: type)
            let paced = colorPercentage(percentage, resetsAt: resetsAt, type: type)
            if isMonochrome {
                return createCircleTemplateImage(percentage: percentage, size: NSSize(width: 18, height: 18), button: button, removeBackground: true, markerFraction: marker)
            } else {
                return createCircleImage(percentage: percentage, size: NSSize(width: 18, height: 18), button: button, removeBackground: removeBackground, markerFraction: marker, colorPercentage: paced, paceColor: paceColor(percentage, resetsAt: resetsAt, type: type))
            }

        case .sevenDay:
            let percentage = data.sevenDay?.percentage ?? (showPlaceholder ? 0 : nil)
            guard let percentage = percentage else { return nil }
            let resetsAt = data.sevenDay?.resetsAt
            let marker = timeMarkerFraction(resetsAt: resetsAt, type: type)
            let paced = colorPercentage(percentage, resetsAt: resetsAt, type: type)
            if isMonochrome {
                return createCircleTemplateImage(percentage: percentage, size: NSSize(width: 18, height: 18), useSevenDayStyle: true, button: button, removeBackground: true, markerFraction: marker)
            } else {
                return createCircleImage(percentage: percentage, size: NSSize(width: 18, height: 18), useSevenDayColor: true, button: button, removeBackground: removeBackground, markerFraction: marker, colorPercentage: paced, paceColor: paceColor(percentage, resetsAt: resetsAt, type: type))
            }

        case .opusWeekly:
            let percentage = data.opus?.percentage ?? (showPlaceholder ? 0 : nil)
            guard let percentage = percentage else { return nil }
            return ShapeIconRenderer.createVerticalRectangleIcon(percentage: percentage, isMonochrome: isMonochrome, button: button, removeBackground: removeBackground, markerFraction: timeMarkerFraction(resetsAt: data.opus?.resetsAt, type: type), colorPercentage: colorPercentage(percentage, resetsAt: data.opus?.resetsAt, type: type), paceColor: paceColor(percentage, resetsAt: data.opus?.resetsAt, type: type))

        case .sonnetWeekly:
            let percentage = data.sonnet?.percentage ?? (showPlaceholder ? 0 : nil)
            guard let percentage = percentage else { return nil }
            return ShapeIconRenderer.createHorizontalRectangleIcon(percentage: percentage, isMonochrome: isMonochrome, button: button, removeBackground: removeBackground, markerFraction: timeMarkerFraction(resetsAt: data.sonnet?.resetsAt, type: type), colorPercentage: colorPercentage(percentage, resetsAt: data.sonnet?.resetsAt, type: type), paceColor: paceColor(percentage, resetsAt: data.sonnet?.resetsAt, type: type))

        case .extraUsage:
            let percentage: Double?
            if let extraUsage = data.extraUsage, extraUsage.enabled {
                percentage = extraUsage.percentage
            } else if showPlaceholder {
                percentage = 0
            } else {
                percentage = nil
            }
            guard let percentage = percentage else { return nil }
            // No window to project across, so `paceColor` ramps on the current percentage. It
            // still has to win over the pink palette: in Usage mode every icon is on the ramp, or
            // the one that is not reads as a bug.
            return ShapeIconRenderer.createHexagonIcon(percentage: percentage, isMonochrome: isMonochrome, button: button, removeBackground: removeBackground, colorOverride: paceColor(percentage, resetsAt: nil, type: type))

        case .codexPrimary, .codexSecondary, .codexExtraUsage:
            // Codex data is rendered separately by createCodexIcon in Phase 4
            // createIconForType only handles Claude UsageData, so return nil here
            return nil
        }
    }

    /// Create a single icon from Codex usage data (Codex only, wired into the UI in Phase 4)
    func createCodexIcon(
        type: LimitType,
        percentage: Double,
        isMonochrome: Bool,
        button: NSStatusBarButton?,
        resetsAt: Date? = nil
    ) -> NSImage? {
        if settings.isLeftOutOfMenuBar(percentage: percentage, of: .codex) { return nil }

        let removeBackground = settings.iconStyleMode == .colorTranslucent
        let marker = timeMarkerFraction(resetsAt: resetsAt, type: type)
        // Pace-aware colours escalate on the projection; the sweep and glyph stay on actual usage
        let paced = colorPercentage(percentage, resetsAt: resetsAt, type: type)

        if settings.compactMenuBar {
            let color = isMonochrome ? nil : compactTextColor(type, percentage: percentage, resetsAt: resetsAt, button: button)
            return createCompactImage(percentage: percentage, color: color, markerFraction: marker, button: button)
        }

        switch type {
        case .codexPrimary:
            if isMonochrome {
                return createCircleTemplateImage(percentage: percentage, size: NSSize(width: 18, height: 18), button: button, removeBackground: true, markerFraction: marker)
            }
            let color = paceColor(percentage, resetsAt: resetsAt, type: type)
                ?? UsageColorScheme.codexPrimaryColorAdaptive(paced, for: button)
            return createCircleImage(percentage: percentage, size: NSSize(width: 18, height: 18), colorOverride: color, button: button, removeBackground: removeBackground, markerFraction: marker)

        case .codexSecondary:
            if isMonochrome {
                return createCircleTemplateImage(percentage: percentage, size: NSSize(width: 18, height: 18), useSevenDayStyle: true, button: button, removeBackground: true, markerFraction: marker)
            }
            let color = paceColor(percentage, resetsAt: resetsAt, type: type)
                ?? UsageColorScheme.codexSecondaryColorAdaptive(paced, for: button)
            return createCircleImage(percentage: percentage, size: NSSize(width: 18, height: 18), colorOverride: color, useDashedStyle: true, button: button, removeBackground: removeBackground, markerFraction: marker)

        case .codexExtraUsage:
            // No window to project across, so the palette is flat and the pace ramp (which reads
            // the current percentage here) takes over whenever Usage mode is on.
            let color = paceColor(percentage, resetsAt: nil, type: type)
                ?? UsageColorScheme.codexExtraUsageColorAdaptive(UsageColorScheme.flatPercentage, for: button)
            return ShapeIconRenderer.createHexagonIcon(percentage: percentage, isMonochrome: isMonochrome, button: button, removeBackground: removeBackground, colorOverride: color)

        default:
            return nil
        }
    }

    // MARK: - Compact Menu Bar

    /// Spacing between neighbouring images: the ring layouts' own value, or the compact style's.
    private func figureSpacing(_ ringSpacing: CGFloat) -> CGFloat {
        settings.compactMenuBar ? CGFloat(CompactMenuBarStyle.shared.spacing) : ringSpacing
    }

    /// The figure a Claude limit shows, and when it resets. nil when there is nothing to show,
    /// with the same placeholder rule as the ring icons (custom mode shows 0).
    private func claudeReading(_ type: LimitType, data: UsageData, showPlaceholder: Bool) -> (percentage: Double, resetsAt: Date?)? {
        let limit: UsageData.LimitData?
        switch type {
        case .fiveHour: limit = data.fiveHour
        case .sevenDay: limit = data.sevenDay
        case .opusWeekly: limit = data.opus
        case .sonnetWeekly: limit = data.sonnet
        case .extraUsage:
            if let extra = data.extraUsage, extra.enabled, let percentage = extra.percentage {
                return (percentage, nil)
            }
            return showPlaceholder ? (0, nil) : nil
        case .codexPrimary, .codexSecondary, .codexExtraUsage:
            return nil
        }
        if let limit { return (limit.percentage, limit.resetsAt) }
        return showPlaceholder ? (0, nil) : nil
    }

    /// The colour the limit's ring would be stroked in, so Color By means the same thing with
    /// or without rings: Category names the limit, Usage ramps blue / amber / red.
    private func compactTextColor(_ type: LimitType, percentage: Double, resetsAt: Date?, button: NSStatusBarButton?) -> NSColor {
        let paced = colorPercentage(percentage, resetsAt: resetsAt, type: type)
        let pace = paceColor(percentage, resetsAt: resetsAt, type: type)
        switch type {
        case .fiveHour: return pace ?? UsageColorScheme.fiveHourColorAdaptive(paced, for: button)
        case .sevenDay: return pace ?? UsageColorScheme.sevenDayColorAdaptive(paced, for: button)
        case .opusWeekly: return pace ?? UsageColorScheme.opusWeeklyColorAdaptive(paced, for: button)
        case .sonnetWeekly: return pace ?? UsageColorScheme.sonnetWeeklyColorAdaptive(paced, for: button)
        case .extraUsage: return pace ?? UsageColorScheme.extraUsageColorAdaptive(UsageColorScheme.flatPercentage, for: button)
        case .codexPrimary: return pace ?? UsageColorScheme.codexPrimaryColorAdaptive(paced, for: button)
        case .codexSecondary: return pace ?? UsageColorScheme.codexSecondaryColorAdaptive(paced, for: button)
        case .codexExtraUsage: return pace ?? UsageColorScheme.codexExtraUsageColorAdaptive(UsageColorScheme.flatPercentage, for: button)
        }
    }

    /// Stacked compact layout: an account's figures on top of each other, first one highest, right aligned so the digits
    /// line up. Three share one column in smaller text, fewer keep the normal size, and four make two columns of two.
    /// A lone figure is centred by `combineIcons`. Any other layout passes straight through.
    private func stackedColumns(_ icons: [NSImage]) -> [NSImage] {
        let style = CompactMenuBarStyle.shared
        guard settings.compactMenuBar, icons.count > 1 else { return icons }
        if style.bars { return [barColumn(icons)] }
        guard style.stacked else { return icons }
        let rows = icons.count == 3 || icons.count > 4 ? 3 : 2
        let gap = CGFloat(rows == 3 ? CompactMenuBarStyle.threeRowGap : style.lineGap)
        // Drawn again and not scaled down, that would blur the digits
        let figures = rows == 2 ? icons : icons.map { icon in
            guard let figure = icon as? FigureImage else { return icon }
            return createPercentageTextImage(percentage: figure.percentage, color: figure.color, fontSize: CompactMenuBarStyle.threeRowFontSize)
        }
        return stride(from: 0, to: figures.count, by: rows).map { start in
            let column = figures[start..<min(start + rows, figures.count)]
            let width = column.map(\.size.width).max() ?? 0
            let height = column.reduce(-gap) { $0 + $1.size.height + gap }
            let image = NSImage(size: NSSize(width: width, height: height))
            image.lockIconFocus()
            var y = height
            for figure in column {
                y -= figure.size.height
                figure.draw(at: NSPoint(x: width - figure.size.width, y: y), from: .zero, operation: .sourceOver, fraction: 1)
                y -= gap
            }
            image.unlockIconFocus()
            image.isTemplate = icons[0].isTemplate
            return image
        }
    }

    /// Knows its figure, so it can be drawn again in another size once it is clear how many share a column
    private final class FigureImage: NSImage {
        var percentage: Double = 0
        var color: NSColor?
    }

    /// The bars of one account on top of each other. The menu bar has room for three, so a fourth limit is only in the panel.
    private func barColumn(_ icons: [NSImage]) -> NSImage {
        let bars = icons.prefix(CompactMenuBarStyle.barsInColumn), bar = CompactMenuBarStyle.barSize, gap: CGFloat = 2
        let column = NSImage(size: NSSize(width: bar.width, height: CGFloat(bars.count) * (bar.height + gap) - gap))
        column.lockIconFocus()
        for (index, icon) in bars.reversed().enumerated() {
            icon.draw(at: NSPoint(x: 0, y: CGFloat(index) * (bar.height + gap)), from: .zero, operation: .sourceOver, fraction: 1)
        }
        column.unlockIconFocus()
        column.isTemplate = icons[0].isTemplate
        return column
    }

    /// Compact style: one limit as its figure or as a small bar, whichever is chosen.
    /// - Parameter color: literal colour, or nil for a template (monochrome) image
    private func createCompactImage(percentage: Double, color: NSColor?, markerFraction: CGFloat?, button: NSStatusBarButton?) -> NSImage {
        CompactMenuBarStyle.shared.bars
            ? createBarImage(percentage: percentage, color: color, markerFraction: markerFraction, button: button)
            : createPercentageTextImage(percentage: percentage, color: color)
    }

    private func createBarImage(percentage: Double, color: NSColor?, markerFraction: CGFloat?, button: NSStatusBarButton?) -> NSImage {
        let size = CompactMenuBarStyle.barSize, rect = NSRect(origin: .zero, size: size), radius = size.height / 2
        // Template keeps only alpha, colour mode resolves against the bar
        let track = color == nil ? NSColor.black.withAlphaComponent(0.25) : UsageColorScheme.menuBarTrack(for: button)
        let image = NSImage(size: size)
        image.lockIconFocus()
        track.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()

        let fraction = min(max(UsagePercentDisplay.displayFraction(percentage), 0), 1)
        if fraction > 0 {
            // Never narrower than it is high, so 1% is a dot.
            let fill = NSRect(x: 0, y: 0, width: max(size.width * fraction, size.height), height: size.height)
            (color ?? .black).setFill()
            NSBezierPath(roundedRect: fill, xRadius: radius, yRadius: radius).fill()
        }

        if let markerFraction {
            // A gap and then the mark in it, like on the rings: on its own neither shows on both the fill and the track
            let x = min(max(size.width * markerFraction, 1.5), size.width - 1.5)
            NSColor.clear.setFill()
            NSRect(x: x - 1.5, y: 0, width: 3, height: size.height).fill(using: .copy)
            (color == nil ? NSColor.black : UsageColorScheme.menuBarForeground(for: button)).setFill()
            NSRect(x: x - 0.5, y: 0, width: 1, height: size.height).fill()
        }
        image.unlockIconFocus()
        image.isTemplate = color == nil
        return image
    }

    /// Compact style: the figure alone as text, no ring or shape around it.
    /// - Parameter color: literal text colour, or nil for a template (monochrome) image
    private func createPercentageTextImage(percentage: Double, color: NSColor?, fontSize: Double? = nil) -> NSImage {
        let style = CompactMenuBarStyle.shared
        // Battery style display flips the figure exactly as it does inside a ring
        let displayPercentage = UsagePercentDisplay.displayPercentage(percentage)
        let text = "\(Int(displayPercentage))" + (style.showPercentSign ? "%" : "")
        // Monospaced digits, so the item does not shuffle its neighbours as a figure ticks over
        let font = NSFont.monospacedDigitSystemFont(ofSize: CGFloat(fontSize ?? style.activeFontSize), weight: style.weight)
        // Template keeps only alpha, so black; colour mode is literal
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color ?? NSColor.black]
        let textSize = text.size(withAttributes: attrs)

        let size: NSSize
        let origin: NSPoint
        if style.stacked {
            // Cropped to the digits (baseline to cap height, which "%" shares), so the line gap
            // is measured between glyphs rather than between line boxes with their padding
            size = NSSize(width: ceil(textSize.width), height: ceil(font.capHeight))
            // The baseline itself: the line box is rounded, which cut the tops off small digits
            origin = NSPoint(x: 0, y: (size.height - font.capHeight) / 2)
        } else {
            size = NSSize(width: ceil(textSize.width), height: max(metricIconSize, ceil(textSize.height)))
            origin = NSPoint(x: 0, y: (size.height - textSize.height) / 2)
        }

        let image = FigureImage(size: size)
        image.percentage = percentage
        image.color = color
        image.lockIconFocus()
        if style.stacked {
            // Without line fragments the origin is the baseline
            text.draw(with: NSRect(origin: origin, size: .zero), options: [], attributes: attrs)
        } else {
            text.draw(at: origin, withAttributes: attrs)
        }
        image.unlockIconFocus()
        image.isTemplate = color == nil
        return image
    }

    /// Create the light separator icon (used by the "no icon" mode)
    private func createMenuBarDividerIcon(isMonochrome: Bool) -> NSImage {
        let width: CGFloat = 5
        let height: CGFloat = metricIconSize
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockIconFocus()

        let lineRect = NSRect(x: (width - 1) / 2, y: 1, width: 1, height: height - 2)
        let linePath = NSBezierPath(rect: lineRect)
        let lineColor = isMonochrome ? NSColor.labelColor : NSColor.secondaryLabelColor
        let gradient = NSGradient(colors: [
            lineColor.withAlphaComponent(0.0),
            lineColor.withAlphaComponent(0.55),
            lineColor.withAlphaComponent(0.55),
            lineColor.withAlphaComponent(0.0)
        ])
        gradient?.draw(in: linePath, angle: 90)

        image.unlockIconFocus()
        if isMonochrome { image.isTemplate = true }
        return image
    }

    /// Create the dot that separates the Claude and Codex groups
    private func createMenuBarDotSeparatorIcon(isMonochrome: Bool, button: NSStatusBarButton?) -> NSImage {
        let diameter: CGFloat = 3
        // Compact mode: no slot padding, the style's spacing alone sets the gap either side
        let width: CGFloat = settings.compactMenuBar ? diameter : 7
        let height: CGFloat = metricIconSize
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockIconFocus()

        let dotRect = NSRect(x: (width - diameter) / 2, y: (height - diameter) / 2, width: diameter, height: diameter)
        // Template keeps only alpha; colour mode resolves against the bar, not the app
        let dotColor = isMonochrome ? NSColor.black : UsageColorScheme.menuBarForeground(for: button)
        dotColor.withAlphaComponent(0.55).setFill()
        NSBezierPath(ovalIn: dotRect).fill()

        image.unlockIconFocus()
        if isMonochrome { image.isTemplate = true }
        return image
    }

}
