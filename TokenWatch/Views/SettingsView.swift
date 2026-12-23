//
//  SettingsView.swift
//  TokenWatch
//

import SwiftUI

/// Settings view
/// A toolbar style layout with four tabs: general settings, accounts, insights and about
struct SettingsView: View {
    /// Single source of truth for the window size, used by both this view's `.frame` and the
    /// window that hosts it. The window carries a frame autosave name, and the restore happens
    /// after creation, so a previously saved width would otherwise win over a change made here.
    /// MenuBarManager re-applies this as the content size for that reason. If the two disagree,
    /// the window opens at the stale saved width.
    static let contentSize = NSSize(width: 520, height: 460)

    @ObservedObject private var settings = UserSettings.shared
    @State private var selectedTab: Int
    @Environment(\.dismiss) private var dismiss
    @StateObject private var localization = LocalizationManager.shared

    init(initialTab: Int = 0) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Preferences-style icon toolbar: items hug their intrinsic width and the group
            // sits centred.
            SettingsTabBar(selection: $selectedTab)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.top, 3)
                .padding(.bottom, 4)
                .background(Color(NSColor.windowBackgroundColor))

            SettingSectionDivider()

            // Content area
            Group {
                switch selectedTab {
                case 0:
                    GeneralSettingsView()
                case 1:
                    AuthSettingsView()
                case 2:
                    InsightsSettingsView()
                case 3:
                    AboutView()
                default:
                    GeneralSettingsView()
                }
            }
        }
        .frame(width: Self.contentSize.width, height: Self.contentSize.height)
        .id(localization.updateTrigger)  // Rebuild the view when the language changes
        #if DEBUG
        .onChange(of: selectedTab) { tab in
            if DevSettingsWindow.isEnabled {
                UserDefaults.standard.set(tab, forKey: DevSettingsWindow.tabKey)
            }
        }
        #endif
    }

    /// The window that hosts this view. Shared by the app and the dev settings window, so the two
    /// cannot drift apart.
    static func makeWindow(initialTab: Int, autosaveName: String) -> NSWindow {
        let window = NSWindow(
            contentViewController: NSHostingController(rootView: SettingsView(initialTab: initialTab).capsuleButtons())
        )
        // No title text and a transparent, full-size-content titlebar, matching the other
        // osx-* apps' settings windows: the selected tab already names what you're looking
        // at, and the tab bar sits at the very top instead of below an empty 28pt band.
        // The close button floats over the bar's left end, which is clear because the tab
        // group is centred.
        window.title = ""
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        // The titlebar band is covered by the SwiftUI tab bar, so background dragging is
        // what keeps the window movable. The panes use stock AppKit controls, which win
        // their mouse-down race against a background drag.
        window.isMovableByWindowBackground = true
        window.setFrameAutosaveName(autosaveName)
        // The autosave restore happens here, carrying whatever size the window had the last
        // time it closed. That would override a change to contentSize, so re-apply it: the
        // size is fixed and owned by the view, only the position is restored.
        window.setContentSize(contentSize)
        return window
    }
}

// MARK: - Preview
struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
    }
}
