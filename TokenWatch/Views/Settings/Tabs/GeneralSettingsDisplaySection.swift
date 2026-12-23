//
//  GeneralSettingsDisplaySection.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI

/// The "display settings" card on the general settings page: the menu bar icon style plus the icon/percentage switches
/// Split out of GeneralSettingsView to keep single file size manageable
struct GeneralSettingsDisplaySection: View {
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var compactStyle = CompactMenuBarStyle.shared

    /// Which of the three colour sources a bar or icon uses. Derived from the two stored settings
    /// rather than stored itself, so nothing had to migrate: Monochrome already won over pace in
    /// every renderer, which is exactly the precedence this enum encodes.
    private enum ColorMode: Int, CaseIterable, Identifiable {
        case monochrome  // one adaptive colour that matches the menu bar
        case limitType   // each limit keeps its own flat hue
        case usage       // blue / amber / red on the percentage used

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .limitType:  return L.Display.colorModeType
            case .usage:      return L.Display.colorModeUsage
            case .monochrome: return L.Display.colorModeMonochrome
            }
        }

        var description: String {
            switch self {
            case .limitType:  return L.Display.colorModeTypeDesc
            case .usage:      return L.Display.colorModeUsageDesc
            case .monochrome: return L.Display.colorModeMonochromeDesc
            }
        }
    }

    private var colorMode: Binding<ColorMode> {
        Binding(
            get: {
                if settings.iconStyleMode == .monochrome { return .monochrome }
                return settings.paceAwareBarColors ? .usage : .limitType
            },
            set: { mode in
                switch mode {
                case .limitType:
                    settings.iconStyleMode = .colorTranslucent
                    settings.paceAwareBarColors = false
                case .usage:
                    settings.iconStyleMode = .colorTranslucent
                    settings.paceAwareBarColors = true
                case .monochrome:
                    settings.iconStyleMode = .monochrome
                    // Left as the user had it: switching to Monochrome and back should not
                    // silently forget that they wanted pace colours.
                    break
                }
            }
        )
    }

    /// How the menu bar draws each limit. Derived like `ColorMode`: rings or numbers is
    /// `compactMenuBar`, bars and one row or two are the compact style's own `bars` and `stacked`.
    private enum MenuBarStyle: CaseIterable {
        case rings, inline, stacked, bars

        var title: String {
            switch self {
            case .rings:   return L.Display.menuBarStyleRings
            case .inline:  return L.Display.menuBarStyleInline
            case .stacked: return L.Display.menuBarStyleStacked
            case .bars:    return L.Display.menuBarStyleBars
            }
        }
    }

    private var menuBarStyle: Binding<MenuBarStyle> {
        Binding(
            get: {
                guard settings.compactMenuBar else { return .rings }
                if compactStyle.bars { return .bars }
                return compactStyle.stacked ? .stacked : .inline
            },
            set: { style in
                if style == .inline || style == .stacked { compactStyle.stacked = style == .stacked }
                compactStyle.bars = style == .bars
                settings.compactMenuBar = style != .rings
            }
        )
    }

    /// Three short peers with one always active, so all of them stay visible
    private var colorModePicker: some View {
        SettingRow(title: L.Display.colorMode) {
            SettingSegments(options: ColorMode.allCases.map { ($0, $0.title) }, selection: colorMode)
                // Keeps the row close to the height of a switch row
                .padding(.vertical, -2)
        }
    }

    /// Two cards: Display, then what only the details panel (the popover) has.
    var body: some View {
        VStack(spacing: GeneralSettingsView.sectionGap) {
            SettingSection(icon: "gauge.with.dots.needle.0percent", title: L.SettingsGeneral.displaySection) {
                VStack(alignment: .leading, spacing: 10) {
                    colorModePicker

                    SettingSectionDivider()

                    SettingRow(title: L.Display.menuBarStyle) {
                        SettingMenu(title: menuBarStyle.wrappedValue.title, selection: menuBarStyle) {
                            ForEach(MenuBarStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                    }

                    SettingSectionDivider()

                    // Battery style display: remaining capacity instead of used percentage
                    SettingToggleRow(title: L.Display.showRemaining, isOn: $settings.showRemainingPercentage)

                    SettingSectionDivider()

                    // Time marker: a tick at how far through the period we are
                    SettingToggleRow(title: L.Display.showTimeMarker, isOn: $settings.showTimeMarker)

                    SettingSectionDivider()

                    // The warning sign in the menu bar and the line in the panel
                    SettingToggleRow(title: L.ServiceStatus.title, isOn: $settings.showServiceStatus)
                }
            }

            // Any change here opens the panel itself for a moment, see `MenuBarManager.showPanelBriefly`
            SettingSection(icon: "list.bullet", title: L.Display.sectionDetails) {
                VStack(alignment: .leading, spacing: 10) {
                    SettingRow(title: L.Display.listStyle) {
                        SettingMenu(title: settings.limitListStyle.title, selection: $settings.limitListStyle) {
                            ForEach(LimitListStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                    }

                    SettingSectionDivider()

                    SettingToggleRow(title: L.PanelUsage.title, isOn: $settings.showUsageTab)

                    SettingSectionDivider()

                    SettingToggleRow(title: L.LiveSessions.title, isOn: $settings.showLiveSessions)
                }
            }
        }
    }
}

private extension LimitListStyle {
    var title: String {
        switch self {
        case .standard: return L.Display.listStyleStandard
        case .compact:  return L.Display.listStyleCompact
        case .detailed: return L.Display.listStyleDetailed
        }
    }
}
