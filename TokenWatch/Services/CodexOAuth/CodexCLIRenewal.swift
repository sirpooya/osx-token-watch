//
//  CodexCLIRenewal.swift
//  TokenWatch
//

import Foundation

/// Has Codex renew its own login once the access token has run out.
///
/// The refresh token is single use, so spending it here could sign the user out of Codex. Instead
/// Codex is started without a window and asked for the rate limits: it renews the token first if it
/// has to, saves it to `~/.codex/auth.json`, and nothing is sent to a model.
@MainActor
final class CodexCLIRenewal {
    static let shared = CodexCLIRenewal { await CodexCLIRenewal.askCodex() }

    private let ask: () async -> Void
    private var running: Task<Void, Never>?
    private var failures = 0
    private var retryAt = Date.distantPast

    init(ask: @escaping () async -> Void) {
        self.ask = ask
    }

    /// - Parameter isRenewed: reads the login again. Codex answers even when it could not renew, so
    ///   only the file says whether it worked.
    func renew(now: Date = Date(), isRenewed: () -> Bool) async -> Bool {
        if let running {
            await running.value
            return isRenewed()
        }
        guard now >= retryAt else { return false }

        let task = Task { await ask() }
        running = task
        await task.value
        running = nil

        if isRenewed() {
            retryNow()
            return true
        }
        // 1 min, doubling, capped at 30. Short at first: right after wake the network is not up yet.
        retryAt = now.addingTimeInterval(min(60 * pow(2, Double(failures)), 30 * 60))
        failures += 1
        return false
    }

    /// The user asked for a refresh, so do not sit out the pause
    func retryNow() {
        failures = 0
        retryAt = .distantPast
    }

    // MARK: - Running Codex

    private nonisolated static func askCodex() async {
        let home = FileManager.default.homeDirectoryForCurrentUser
        guard let codex = installedCopies(home: home).first else { return }
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                run(codex, codexHome: home.appendingPathComponent(".codex"))
                continuation.resume()
            }
        }
    }

    /// Every place Codex is installed to: the command line tool, inside the desktop apps, and inside
    /// the editor extension (newest first). Many people only have one of the last two.
    nonisolated static func installedCopies(home: URL, root: URL = URL(fileURLWithPath: "/")) -> [URL] {
        let files = FileManager.default
        let tools = [".local/bin", ".npm-global/bin", ".bun/bin", ".volta/bin", "Library/pnpm", "Library/pnpm/bin"]
            .map { home.appendingPathComponent($0) }
            + ["opt/homebrew/bin", "usr/local/bin"].map { root.appendingPathComponent($0) }
        let apps = [
            "Applications/ChatGPT.app/Contents/Resources/codex-cli/bin",
            "Applications/Codex.app/Contents/Resources"
        ].map { root.appendingPathComponent($0) }

        func contents(_ folder: URL) -> [URL] {
            (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        }
        func modified(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        }
        let extensions = [".vscode", ".cursor"]
            .flatMap { contents(home.appendingPathComponent("\($0)/extensions")) }
            .filter { $0.lastPathComponent.hasPrefix("openai.chatgpt-") }
            .sorted { modified($0) > modified($1) }
            .flatMap { contents($0.appendingPathComponent("bin")) }
            .filter { $0.lastPathComponent.hasPrefix("macos-") }

        return (tools + apps + extensions)
            .map { $0.appendingPathComponent("codex") }
            .filter { files.isExecutableFile(atPath: $0.path) }
    }

    /// Blocks until Codex has answered, quit, or run past the timeout
    nonisolated static func run(
        _ codex: URL,
        codexHome: URL,
        environment extra: [String: String] = [:],
        timeout: TimeInterval = 30
    ) {
        let process = Process()
        process.executableURL = codex
        process.arguments = ["app-server"]
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        // An npm install is a Node script, and an app opened from Finder has a bare PATH
        let path = [codex.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        process.environment = ProcessInfo.processInfo.environment
            .merging(["PATH": path.joined(separator: ":"), "CODEX_HOME": codexHome.path]) { $1 }
            .merging(extra) { $1 }
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // Writing to a Codex that already quit must fail, not take this app down
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        guard (try? process.run()) != nil else { return }
        let stop = DispatchWorkItem { process.terminate() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: stop)

        let requests = """
        {"id":1,"method":"initialize","params":{"clientInfo":{"name":"token-watch","version":"1"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read"}

        """
        try? input.fileHandleForWriting.write(contentsOf: Data(requests.utf8))

        var received = Data()
        while !hasAnswer(received) {
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { break }
            received.append(chunk)
        }
        // The new token is on disk before Codex answers, so it can go now
        stop.cancel()
        try? input.fileHandleForWriting.close()
        process.terminate()
    }

    private nonisolated static func hasAnswer(_ output: Data) -> Bool {
        output.split(separator: 0x0A).contains { line in
            let message = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any]
            return message?["id"] as? Int == 2
        }
    }
}
