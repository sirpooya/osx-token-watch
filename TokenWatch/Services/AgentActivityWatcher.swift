//
//  AgentActivityWatcher.swift
//  TokenWatch
//

import CoreServices
import Foundation

/// Notices Claude Code or Codex being used on this Mac, so the adaptive refresh speeds up when work
/// starts instead of at the next slow poll, which can be 15 minutes away.
///
/// macOS reports that something under their log folders changed. No log is opened and no process is
/// looked at.
@MainActor
final class AgentActivityWatcher {
    private let onActivity: () -> Void
    private var stream: FSEventStreamRef?

    init(onActivity: @escaping () -> Void) {
        self.onActivity = onActivity
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// - Parameter latency: seconds of changes reported as one, since a session writes all the time
    func start(home: URL = FileManager.default.homeDirectoryForCurrentUser, latency: TimeInterval = 20) {
        guard stream == nil else { return }
        let folders = [".claude/projects", ".codex/sessions"].map { home.appendingPathComponent($0).path }
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        guard let stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            guard let info else { return }
            // Delivered on the main queue, set below
            MainActor.assumeIsolated {
                Unmanaged<AgentActivityWatcher>.fromOpaque(info).takeUnretainedValue().onActivity()
            }
        }, &context, folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
           FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }
}
