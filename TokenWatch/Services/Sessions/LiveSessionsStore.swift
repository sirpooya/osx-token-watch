//
//  LiveSessionsStore.swift
//  TokenWatch
//

import AppKit
import Combine

/// The open sessions, looked up again every few seconds while the panel is on screen and never otherwise
@MainActor
final class LiveSessionsStore: ObservableObject {
    struct Row: Identifiable, Equatable {
        let session: AgentSession
        /// The app its window belongs to, nil when there is none (tmux, a remote login)
        let app: App?
        var id: String { session.id }
    }

    struct App: Equatable, Sendable {
        let pid: pid_t
        let name: String
        let bundleID: String
    }

    static let shared = LiveSessionsStore()

    @Published private(set) var rows: [Row] = []

    private var codex = CodexSessionFiles()
    private var task: Task<Void, Never>?

    /// Called right before the panel opens. The first look is not put off, or the panel would open without
    /// the list and grow a moment later.
    func start() {
        stop()
        guard UserSettings.shared.showLiveSessions else {
            rows = []
            return
        }
        #if DEBUG
        if DemoRun.isOn {
            rows = Self.sample
            return
        }
        #endif
        (rows, codex) = Self.look(codex)
        task = Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard let files = self?.codex, !Task.isCancelled else { return }
                let result = await Task.detached(priority: .userInitiated) { Self.look(files) }.value
                guard let self, !Task.isCancelled else { return }
                self.codex = result.codex
                if self.rows != result.rows { self.rows = result.rows }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    // MARK: - Looking Up

    private nonisolated static func look(_ files: CodexSessionFiles) -> (rows: [Row], codex: CodexSessionFiles) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexPIDs = ProcessLookup.all(named: "codex")
        var codex = files
        let sessions = ClaudeSessionFiles.read(home: home)
            + codex.read(home: home, processes: codexPIDs.map { ($0, ProcessLookup.folder($0) ?? "") })

        let codexApps = codexPIDs.compactMap(app(of:))
        let rows = AgentSession.inOrder(sessions).map { session -> Row in
            if session.pid > 0 { return Row(session: session, app: app(of: session.pid)) }
            // Codex runs one server per app rather than one per session, so the origin decides
            let isDesktop = session.origin.lowercased().contains("desktop")
            let match = codexApps.first {
                let isOpenAI = $0.bundleID.hasPrefix("com.openai.")
                return session.isInEditor ? !isOpenAI : isDesktop && isOpenAI
            }
            return Row(session: session, app: match)
        }
        return (rows, codex)
    }

    /// Goes up from a program to the app it was started in
    private nonisolated static func app(of pid: pid_t) -> App? {
        var pid = pid
        for _ in 0..<16 {
            guard pid > 1, let info = ProcessLookup.info(pid) else { return nil }
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
                let bundleID = app.bundleIdentifier ?? ""
                return App(pid: pid, name: bundleID == "com.microsoft.VSCode" ? "VS Code" : app.localizedName ?? "", bundleID: bundleID)
            }
            pid = info.parent
        }
        return nil
    }

    // MARK: - Opening

    /// Brings the session's window to the front. An editor is asked to open the project folder, which
    /// brings up the window that already has it. A terminal comes up with the window it had in front:
    /// picking one of its windows would need the Accessibility permission.
    func open(_ row: Row) {
        guard let app = row.app, let running = NSRunningApplication(processIdentifier: app.pid) else { return }
        if row.session.isInEditor, let url = running.bundleURL {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.open([URL(fileURLWithPath: row.session.folder, isDirectory: true)], withApplicationAt: url,
                                    configuration: configuration)
        } else {
            running.unhide()
            running.activate(options: [.activateIgnoringOtherApps])
        }
    }

    // MARK: - Demo

    #if DEBUG
    private static var sample: [Row] {
        func row(_ provider: ProviderType, _ title: String, _ folder: String, _ app: String, _ state: AgentSession.State, _ minutes: Double) -> Row {
            Row(session: AgentSession(id: title, provider: provider, title: title, folder: "/Users/demo/" + folder, origin: "cli", state: state,
                                      since: Date().addingTimeInterval(-minutes * 60), pid: 0), app: App(pid: 0, name: app, bundleID: ""))
        }
        return [
            row(.claude, "Checkout tests", "shop-api", "Terminal", .waiting, 1),
            row(.codex, "Login screen", "mobile-app", "VS Code", .working, 18),
            row(.claude, "Search page", "shop-web", "VS Code", .working, 4),
            row(.claude, "docs-site", "docs-site", "iTerm2", .idle, 72),
            row(.claude, "Release notes", "docs-site", "iTerm2", .idle, 190)
        ]
    }
    #endif
}
