//
//  ServiceStatusStore.swift
//  TokenWatch
//

import Combine
import Foundation

/// Watches Claude's and OpenAI's public status pages for the accounts that are signed in, so the menu bar
/// can say that it is them and not you. Plain requests: no login and nothing about the user is sent.
@MainActor
final class ServiceStatusStore: ObservableObject {
    static let shared = ServiceStatusStore()

    /// Only what has a problem right now
    @Published private(set) var problems: [ProviderType: ServiceStatus] = [:]

    private let settings = UserSettings.shared
    private var checkedAt: [ProviderType: Date] = [:]
    private var lastTry = Date.distantPast
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private static let interval: TimeInterval = 300
    /// How long an old answer stands when the page cannot be reached
    private static let keepFor: TimeInterval = 1800

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// Called once by the menu bar. The settings window alone never starts it.
    func start() {
        guard timer == nil else { return }
        settings.$showServiceStatus
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isOn in
                if isOn { self?.check() } else { self?.problems = [:] }
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: .accountChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.check() }
            .store(in: &cancellables)
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                // Manual refresh means nothing on its own, this included
                guard let self, self.settings.refreshMode != .manual else { return }
                self.check()
            }
        }
        timer?.tolerance = 30
    }

    /// The panel is being opened, so an answer from minutes ago is worth asking again
    func checkIfOld() {
        if Date().timeIntervalSince(lastTry) > 60 { check() }
    }

    private func check() {
        guard settings.showServiceStatus else { return }
        lastTry = Date()
        #if DEBUG
        if DemoRun.isOn {
            // `defaults write in.pooya.tokenwatch.demo demo.status slow` (or none)
            let sample = UserDefaults.standard.string(forKey: "demo.status") ?? "down"
            problems = sample == "none" ? [:] : [.claude: ServiceStatus(level: sample == "down" ? .down : .slow, service: "Claude Code",
                                                                        since: Date().addingTimeInterval(-2400))]
            return
        }
        #endif

        for provider in ProviderType.allCases {
            guard provider == .claude ? settings.hasValidCredentials : settings.hasValidCodexCredentials else {
                set(nil, for: provider)
                continue
            }
            Task {
                do {
                    let url = provider == .claude ? ServiceStatusPage.claudeURL : ServiceStatusPage.codexURL
                    let (data, _) = try await Self.session.data(from: url)
                    let status = try provider == .claude ? ServiceStatusPage.claude(data) : ServiceStatusPage.codex(data)
                    checkedAt[provider] = Date()
                    // Switched off while the page was loading
                    if settings.showServiceStatus { set(status, for: provider) }
                } catch {
                    if Date().timeIntervalSince(checkedAt[provider] ?? .distantPast) > Self.keepFor { set(nil, for: provider) }
                }
            }
        }
    }

    private func set(_ status: ServiceStatus?, for provider: ProviderType) {
        if problems[provider] != status { problems[provider] = status }
    }
}
