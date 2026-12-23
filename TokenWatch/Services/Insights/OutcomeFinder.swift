//
//  OutcomeFinder.swift
//  TokenWatch
//
//  What became of the work of each session, from the files it edited and the git history of the
//  repositories they are in.
//

import Foundation

nonisolated enum SessionOutcome: String, CaseIterable {
    /// A file it edited was committed later, and that commit is on the main branch
    case main
    /// Only on another branch so far
    case branch
    /// Edited files in a repository, and none of them was committed since
    case uncommitted
    /// Committed and taken back
    case reverted
    /// Nothing was edited: questions, research, commands
    case noEdits
    /// Most of the edited files are in no repository, or their folder is gone
    case noGit
}

nonisolated enum OutcomeFinder {
    private struct Commit {
        var time: Double
        var isMain: Bool
        var isReverted: Bool
    }

    /// Commits by the file they changed, relative to the repository
    private typealias History = [String: [Commit]]

    private struct Edited {
        /// Repository to file to when it was first edited
        var files: [String: [String: Double]] = [:]
        var outside = Set<String>()
    }

    /// By session id. Only looks at repositories, nothing in them is changed.
    static func outcomes(index: UsageLogIndex, home: URL) -> [String: SessionOutcome] {
        guard let git = gitPath else { return [:] }
        var repositories = Repositories(home: home.path)
        var sessions: [String: Edited] = [:]
        var oldest = Double.infinity
        for file in index.files {
            let key = file.session.isEmpty ? file.path : file.session
            var edited = sessions[key] ?? Edited()
            for event in file.tools where event.kind == .edit {
                let name = file.strings[Int(event.name)]
                let path = name.hasPrefix("/") ? name : file.folder + "/" + name
                if isScratch(path, home: home.path) { continue }
                guard let place = repositories.place(of: path) else { edited.outside.insert(path); continue }
                edited.files[place.root, default: [:]][place.path] = min(edited.files[place.root]?[place.path] ?? .infinity, event.time)
                oldest = min(oldest, event.time)
            }
            sessions[key] = edited
        }

        let roots = Array(Set(sessions.values.flatMap(\.files.keys)))
        var histories: [String: History] = [:]
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: roots.count) { number in
            let history = history(of: roots[number], since: oldest, git: git)
            lock.lock()
            histories[roots[number]] = history
            lock.unlock()
        }
        return sessions.mapValues { outcome(of: $0, histories: histories) }
    }

    /// Notes and tries on the way, not the work itself
    private static func isScratch(_ path: String, home: String) -> Bool {
        ["/tmp/", "/private/tmp/", "/var/folders/", "/private/var/folders/", home + "/.claude/projects/", home + "/.claude/plans/"]
            .contains(where: path.hasPrefix)
    }

    private static func outcome(of edited: Edited, histories: [String: History]) -> SessionOutcome {
        let count = edited.files.values.reduce(0) { $0 + $1.count }
        // One small file in a repository says nothing about a game that is in none
        if edited.outside.count > count { return .noGit }
        if count == 0 { return .noEdits }
        var isOnBranch = false
        var isReverted = false
        for (root, files) in edited.files {
            for (path, time) in files {
                // A minute early: a commit's time has no fraction, and a hook can write the file again
                for commit in histories[root]?[path] ?? [] where commit.time >= time - 60 {
                    if commit.isReverted { isReverted = true } else if commit.isMain { return .main } else { isOnBranch = true }
                }
            }
        }
        return isOnBranch ? .branch : isReverted ? .reverted : .uncommitted
    }

    // MARK: - Repositories

    private struct Repositories {
        let home: String
        private var known: [String: String?] = [:]

        init(home: String) { self.home = home }

        mutating func place(of path: String) -> (root: String, path: String)? {
            var path = path
            // Claude Code's own worktrees are usually gone by now, their commits are in the main repository
            if let range = path.range(of: "/.claude/worktrees/") {
                let inside = path[range.upperBound...].drop { $0 != "/" }
                path = String(path[..<range.lowerBound] + inside)
            }
            guard let root = root(of: (path as NSString).deletingLastPathComponent) else { return nil }
            return (root, String(path.dropFirst(root.count + 1)))
        }

        private mutating func root(of folder: String) -> String? {
            // A repository in the home folder is somebody's dotfiles, not the project
            guard folder.count > 1, folder != home else { return nil }
            if let root = known[folder] { return root }
            let root = FileManager.default.fileExists(atPath: folder + "/.git") ? folder
                : root(of: (folder as NSString).deletingLastPathComponent)
            known[folder] = .some(root)
            return root
        }
    }

    // MARK: - Git

    /// Not /usr/bin/git: without the developer tools that one asks to install them
    private static let gitPath = [
        "/Library/Developer/CommandLineTools/usr/bin/git", "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
        "/opt/homebrew/bin/git", "/usr/local/bin/git"
    ].first(where: FileManager.default.isExecutableFile)

    private static func history(of root: String, since: Double, git: String) -> History {
        let since = "--since=@\(Int(since) - 86_400)"
        let named = run(git, in: root, ["for-each-ref", "--format=%(refname)", "refs/heads/main", "refs/heads/master", "refs/remotes/origin/HEAD"])
            .split(separator: "\n").map(String.init)
        let main = Set(run(git, in: root, ["rev-list", since] + (named.isEmpty ? ["HEAD"] : named) + ["--"]).split(separator: "\n"))
        // The author's time stays the same when a commit is rebased or amended
        let log = run(git, in: root, ["log", "--all", "--no-merges", since, "--name-only", "--format=%x01%H%x02%at%x02%b%x03"])

        var reverted = Set<Substring>()
        var commits: [(hash: Substring, time: Double, files: [Substring])] = []
        for entry in log.split(separator: "\u{1}") {
            let parts = entry.split(separator: "\u{3}", maxSplits: 1, omittingEmptySubsequences: false)
            let head = parts[0].split(separator: "\u{2}", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 2, head.count == 3, let time = Double(head[1]) else { continue }
            // Newest first, so a revert that was itself taken back is known by now and undoes nothing
            var rest = reverted.contains(head[0]) ? "" : head[2]
            while let found = rest.range(of: "This reverts commit ") {
                rest = rest[found.upperBound...]
                reverted.insert(rest.prefix { $0.isHexDigit })
            }
            // The commit that takes another one back is not where the work landed
            if head[2].hasPrefix("This reverts commit ") { continue }
            commits.append((head[0], time, parts[1].split(separator: "\n")))
        }
        var history: History = [:]
        for commit in commits {
            let entry = Commit(time: commit.time, isMain: main.contains(commit.hash), isReverted: reverted.contains(commit.hash))
            for file in commit.files { history[String(file), default: []].append(entry) }
        }
        return history
    }

    private static func run(_ git: String, in root: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: git)
        // Nothing of the repository's own setup is run, and its index is not written to
        process.arguments = ["-C", root, "-c", "core.quotepath=off", "-c", "core.fsmonitor=false", "-c", "log.showSignature=false"] + arguments
        process.environment = ["GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0", "HOME": NSHomeDirectory(), "LC_ALL": "C"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let stop = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: stop)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        stop.cancel()
        return String(decoding: data, as: UTF8.self)
    }
}

nonisolated extension InsightsReport {
    /// Its sessions by what became of them, in the order of `SessionOutcome`
    func outcomes(_ known: [String: SessionOutcome]) -> [(outcome: SessionOutcome, group: UsageGroup, sessions: Int)] {
        var groups: [SessionOutcome: (group: UsageGroup, sessions: Int)] = [:]
        for session in sessions {
            guard let outcome = known[session.id] else { continue }
            var entry = groups[outcome] ?? (UsageGroup(id: outcome.rawValue, name: outcome.rawValue), 0)
            entry.group.amount.parts += session.amount.parts
            entry.group.costs[session.provider, default: 0] += session.amount.cost
            entry.sessions += 1
            groups[outcome] = entry
        }
        return SessionOutcome.allCases.compactMap { outcome in groups[outcome].map { (outcome, $0.group, $0.sessions) } }
    }
}
