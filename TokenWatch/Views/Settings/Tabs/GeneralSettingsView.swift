//
//  GeneralSettingsView.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI
import ServiceManagement

/// General settings page
/// A card layout covering launch at login, display settings, refresh settings and language
/// Each card's content is split by topic into GeneralSettings*Section.swift, to keep this file manageable
struct GeneralSettingsView: View {
    @ObservedObject private var settings = UserSettings.shared
    @State private var showErrorAlert = false
    @State private var errorMessage = ""

    private var refreshChoiceTitle: String {
        guard settings.refreshMode == .fixed else { return settings.refreshMode.localizedName }
        return L.Refresh.minutes(settings.refreshInterval / 60)
    }

    private enum RefreshChoice: Hashable {
        case manual, adaptive
        /// Seconds
        case every(Int)
    }

    private var refreshChoice: Binding<RefreshChoice> {
        Binding(
            get: {
                switch settings.refreshMode {
                case .manual: return .manual
                case .smart: return .adaptive
                case .fixed: return .every(settings.refreshInterval)
                }
            },
            set: { choice in
                switch choice {
                case .manual: settings.refreshMode = .manual
                case .adaptive: settings.refreshMode = .smart
                case .every(let seconds):
                    settings.refreshInterval = seconds
                    settings.refreshMode = .fixed
                }
            }
        )
    }

    /// The one gap between the preview and all the cards
    static let sectionGap: CGFloat = 22

    var body: some View {
        ScrollView {
            VStack(spacing: Self.sectionGap) {
                // First on the page: it shows what the settings below do and is not one of them
                MenuBarPreviewCard()

                GeneralSettingsDisplaySection()

                // Refresh settings card
                SettingSection(
                    icon: "clock.arrow.trianglehead.2.counterclockwise.rotate.90",
                    iconColor: .green,
                    title: L.SettingsGeneral.refreshSection
                ) {
                    // One menu for both stored settings. As two radios plus an interval menu that
                    // came and went, it took three controls to make one choice.
                    SettingRow(title: L.SettingsGeneral.refreshInterval) {
                        SettingMenu(title: refreshChoiceTitle, selection: refreshChoice) {
                            Text(RefreshMode.manual.localizedName).tag(RefreshChoice.manual)
                            ForEach(RefreshInterval.allCases, id: \.rawValue) { interval in
                                Text(interval.localizedName).tag(RefreshChoice.every(interval.rawValue))
                            }
                            Text(RefreshMode.smart.localizedName).tag(RefreshChoice.adaptive)
                        }
                    }
                }

                // App behaviour. Notifications, launch at login and language were a card each, one control
                // under a heading that said the same thing as the row.
                SettingSection(
                    icon: "gearshape",
                    iconColor: .gray,
                    title: L.SettingsTab.general
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        SettingToggleRow(
                            title: L.SettingsNotification.enable,
                            isOn: $settings.notificationsEnabled
                        )

                        SettingSectionDivider()

                        SettingRow(title: L.SettingsGeneral.launchAtLogin) {
                            // The status badge only earns its place when the user has to do
                            // something about it. "Not Found" and "Not Enabled" are SMAppService
                            // registration states the switch itself already conveys, and they read
                            // as errors next to an off switch.
                            if settings.launchAtLoginStatus == .requiresApproval {
                                HStack(spacing: 4) {
                                    Image(systemName: statusIcon)
                                        .foregroundColor(statusColor)
                                        .font(.caption)
                                    Text(statusText)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }

                            Toggle("", isOn: $settings.launchAtLogin)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .focusable(false)
                                .labelsHidden()
                        }

                        SettingSectionDivider()

                        SettingRow(title: L.SettingsGeneral.languageSection) {
                            SettingMenu(title: settings.language.localizedName, selection: $settings.language) {
                                ForEach(AppLanguage.allCases, id: \.self) { Text($0.localizedName).tag($0) }
                            }
                        }
                    }
                }
            }
            .settingColumn()
            .padding()
        }
        .onAppear {
            // Sync the state when the settings page opens
            settings.syncLaunchAtLoginStatus()

            // Listen for the error notification
            NotificationCenter.default.addObserver(
                forName: .launchAtLoginError,
                object: nil,
                queue: .main
            ) { notification in
                handleLaunchError(notification)
            }
        }
        .alert(isPresented: $showErrorAlert) {
            Alert(
                title: Text(L.LaunchAtLogin.errorTitle),
                message: Text(errorMessage),
                dismissButton: .default(Text(L.Update.okButton))
            )
        }
    }

    // MARK: - Computed Properties

    /// Status icon
    private var statusIcon: String {
        switch settings.launchAtLoginStatus {
        case .enabled:
            return "checkmark.circle.fill"
        case .requiresApproval:
            return "exclamationmark.circle.fill"
        case .notRegistered:
            return "circle"
        case .notFound:
            return "xmark.circle.fill"
        @unknown default:
            // An unknown state is treated as not enabled, and the real state is synced in onAppear
            return "circle"
        }
    }

    /// Status color
    private var statusColor: Color {
        switch settings.launchAtLoginStatus {
        case .enabled:
            return .green
        case .requiresApproval:
            return .orange
        case .notRegistered:
            return .secondary
        case .notFound:
            return .red
        @unknown default:
            // Treat an unknown state as not enabled
            return .secondary
        }
    }

    /// Status text
    private var statusText: String {
        switch settings.launchAtLoginStatus {
        case .enabled:
            return L.LaunchAtLogin.statusEnabled
        case .requiresApproval:
            return L.LaunchAtLogin.statusRequiresApproval
        case .notRegistered:
            return L.LaunchAtLogin.statusDisabled
        case .notFound:
            return L.LaunchAtLogin.statusNotFound
        @unknown default:
            // Treat an unknown state as not enabled
            return L.LaunchAtLogin.statusDisabled
        }
    }

    // MARK: - Error Handling

    /// Handle a launch at login error
    private func handleLaunchError(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let error = userInfo["error"] as? Error,
              let operation = userInfo["operation"] as? String else {
            return
        }

        let operationType = operation == "enable" ? L.LaunchAtLogin.errorEnable : L.LaunchAtLogin.errorDisable
        errorMessage = "\(operationType)\n\n\(error.localizedDescription)"
        showErrorAlert = true
    }
}
