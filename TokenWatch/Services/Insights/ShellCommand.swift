//
//  ShellCommand.swift
//  TokenWatch
//
//  Which programs a shell line runs.
//

import Foundation

nonisolated struct ShellCommand: Equatable {
    var name: String
    /// "commit" of `git commit`. Only kept for git.
    var verb = ""

    var isCommit: Bool { name == "git" && verb == "commit" }

    /// Only looks and changes nothing, so it does not check an edit either
    var isLookup: Bool {
        name == "git" ? Self.gitLookups.contains(verb) : Self.lookups.contains(name)
    }

    private static let lookups: Set<String> = [
        "rg", "grep", "egrep", "fgrep", "ag", "cat", "head", "tail", "less", "more", "ls", "find", "fd", "tree", "wc", "stat", "file",
        "du", "df", "which", "type", "pwd", "printenv", "env", "readlink", "realpath", "basename", "dirname", "jq", "diff", "echo",
        "printf", "sleep", "sort", "uniq", "cut", "tr"
    ]
    private static let gitLookups: Set<String> = [
        "log", "diff", "status", "show", "blame", "grep", "shortlog", "describe", "rev-parse", "ls-files"
    ]
    /// The command comes after these
    private static let prefixes: Set<String> = [
        "sudo", "doas", "npx", "bunx", "time", "nice", "nohup", "stdbuf", "exec", "command", "do", "then", "else", "if", "while", "until", "!", "{", "("
    ]
    /// No program of their own
    private static let ignored: Set<String> = ["cd", "true", "false", "for", "done", "fi", "esac", "case", "export", "set", "local", "return", "wait", "break", "continue"]

    static func all(in line: String) -> [ShellCommand] {
        // Text out of a log is still Foundation's, and walking that letter by letter is many times slower
        segments(of: String(decoding: line.utf8.prefix(20_000), as: UTF8.self)).compactMap(command)
    }

    private static func command(_ segment: String) -> ShellCommand? {
        var words = segment.split(whereSeparator: \.isWhitespace).map(String.init)[...]
        while let word = words.first, prefixes.contains(word) || isAssignment(word) { words = words.dropFirst() }
        guard let first = words.first else { return nil }
        let name = (first as NSString).lastPathComponent
        guard !ignored.contains(name), let start = name.unicodeScalars.first, start.isASCII, start.properties.isAlphabetic,
              name.unicodeScalars.allSatisfy({ $0.isASCII && ($0.properties.isAlphabetic || "0123456789._+-".unicodeScalars.contains($0)) })
        else { return nil }
        guard name == "git" else { return ShellCommand(name: name) }
        words = words.dropFirst()
        while let option = words.first, option.hasPrefix("-") { words = words.dropFirst(option == "-C" || option == "-c" ? 2 : 1) }
        return ShellCommand(name: name, verb: words.first ?? "")
    }

    private static func isAssignment(_ word: String) -> Bool {
        guard let equals = word.firstIndex(of: "="), equals != word.startIndex else { return false }
        return word[..<equals].allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// The line cut at `;`, `|`, `&` and line ends. Quoted text and heredocs are blanked: what they hold
    /// is not run by this shell.
    private static func segments(of line: String) -> [String] {
        var segments = [""]
        var heredocs: [String] = []
        // A quoted script goes on over several lines
        var quote: Character?
        var line = line.contains("\\\n") ? line.replacingOccurrences(of: "\\\n", with: " ") : line
        line.makeContiguousUTF8()
        for row in line.split(separator: "\n", omittingEmptySubsequences: false) {
            if let end = heredocs.first {
                if row.trimmingCharacters(in: .whitespaces) == end { heredocs.removeFirst() }
                continue
            }
            if quote == nil { segments.append("") }
            let isQuoted = quote != nil
            var last: Character = " "
            for character in row {
                if let open = quote {
                    if character == open, last != "\\" { quote = nil }
                } else if character == "'" || character == "\"" {
                    quote = character
                    // Something stays, so a quoted program is not skipped to its first option
                    segments[segments.count - 1].append("_")
                } else if character == "#", last.isWhitespace {
                    break
                } else if character == ";" || character == "|" || character == "&" && last != ">" {
                    segments.append("")
                } else {
                    segments[segments.count - 1].append(character)
                }
                last = character
            }
            if !isQuoted { heredocs = heredocEnds(in: String(row)) }
        }
        return segments
    }

    private static let heredoc = try? NSRegularExpression(pattern: #"<<-?\s*\\?['"]?([A-Za-z_]\w*)['"]?"#)

    private static func heredocEnds(in row: String) -> [String] {
        guard row.contains("<<"), !row.contains("<<<") else { return [] }
        return (heredoc?.matches(in: row, range: NSRange(row.startIndex..., in: row)) ?? []).compactMap {
            Range($0.range(at: 1), in: row).map { String(row[$0]) }
        }
    }
}
