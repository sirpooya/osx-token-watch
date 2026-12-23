//
//  DemoShots.swift
//  TokenWatch
//

#if DEBUG
import AppKit
import SwiftUI

/// `scripts/demo.sh --shots`: draws the demo's pages into PNG files without putting a window on the screen, then quits.
/// For looking at a change while somebody is working on this Mac.
enum DemoShots {
    static func takeIfAsked(_ manager: MenuBarManager) {
        guard DemoRun.isOn, let folder = ProcessInfo.processInfo.environment["TOKENWATCH_SHOTS"] else { return }
        let directory = URL(fileURLWithPath: folder)
        Task { @MainActor in
            // The made-up figures arrive first
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                await shoot(manager.panelForShot, "panel-\(name)", appearance, directory)
                for tab in 0..<3 {
                    await shoot(SettingsView(initialTab: tab).capsuleButtons(), "settings-\(tab)-\(name)", appearance, directory)
                }
                for provider in [ProviderPage.claude, .codex, .tool(.cursor), .tool(.gemini)] {
                    await shoot(ProviderDetail(provider: provider) {}.settingColumn().padding().frame(width: 520).capsuleButtons(),
                                "provider-\(provider.id)-\(name)", appearance, directory)
                }
                // Below the fold of the Insights tab, once per period
                for period in InsightsPeriod.allCases {
                    await shoot(LimitsCard(period: period).frame(width: 488).padding(16), "limits-\(period)-\(name)", appearance, directory)
                }
                // Below the fold of the General tab
                await shoot(GeneralSettingsDisplaySection().frame(width: 380).padding(20), "display-\(name)", appearance, directory)
                let link = URL(string: "https://example.com/login")!
                await shoot(ToolCodeView(login: .preview(.waiting(page: link, code: "AB12-CD34"))).capsuleButtons(), "login-code-\(name)", appearance, directory)
                let found = FoundLogin.all()
                await shoot(WelcomeView(found: found).capsuleButtons(), "welcome-\(name)", appearance, directory)
            }
            if let icon = manager.iconForShot { save(NSHostingView(rootView: Image(nsImage: icon).padding(6).background(Color.gray)), "menubar", directory) }
            NSApp.terminate(nil)
        }
    }

    private static func shoot(_ view: some View, _ name: String, _ appearance: NSAppearance.Name, _ directory: URL) async {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        // Far outside every display, but in a window: scroll views and switches only draw in one
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 320, height: 400), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.orderBack(nil)
        try? await Task.sleep(nanoseconds: 700_000_000)
        window.setContentSize(host.fittingSize)
        try? await Task.sleep(nanoseconds: 300_000_000)
        save(host, name, directory)
        window.close()
    }

    private static func save(_ view: NSView, _ name: String, _ directory: URL) {
        if view.window == nil { view.setFrameSize(view.fittingSize) }
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(name + ".png"))
    }
}
#endif
