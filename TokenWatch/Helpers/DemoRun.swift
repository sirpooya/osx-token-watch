//
//  DemoRun.swift
//  TokenWatch
//

import Foundation

/// `scripts/demo.sh`: made-up accounts and figures. Everything that could reach a real login on this
/// Mac checks this first, because the Keychain is shared by every copy of the app.
enum DemoRun {
    #if DEBUG
    nonisolated static var isOn: Bool { UserDefaults.standard.bool(forKey: "debugModeEnabled") }
    #else
    nonisolated static let isOn = false
    #endif
}
