//
//  WelcomeView.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI

/// First launch login UI
/// One page: sign in to Claude or Codex. Its content is SetupStepView.swift.
struct WelcomeView: View {
    /// Logins already on this Mac, looked up once before the window is made: its size depends on them
    let found: [FoundLogin]

    /// The window is created with this same value as its contentSize, and the two have to agree or the centering comes out wrong.
    static func contentSize(found: [FoundLogin]) -> NSSize {
        // Two rows fit, every further one is 47 with its line
        NSSize(width: 300, height: 424 + max(0, found.count - 2) * 47)
    }

    @ObservedObject private var settings = UserSettings.shared
    @Environment(\.dismiss) private var dismiss
    @StateObject private var localization = LocalizationManager.shared

    var body: some View {
        SetupStepView(onSignedIn: finishSetup, found: found)
            .frame(width: Self.contentSize(found: found).width, height: Self.contentSize(found: found).height)
            .id(localization.updateTrigger)
    }

    // MARK: - Navigation Methods

    /// Finish first time setup.
    /// The account was already stored by whichever sign in ran, so that path creates no account here.
    /// Closing the window lands here too (see willClose in showWelcomeWindow), which counts as configuring later.
    private func finishSetup() {
        settings.isFirstLaunch = false

        // Post the notification that starts the data refresh
        NotificationCenter.default.post(name: .openSettings, object: nil)

        dismiss()
    }
}
