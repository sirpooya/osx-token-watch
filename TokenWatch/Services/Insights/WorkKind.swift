//
//  WorkKind.swift
//  TokenWatch
//
//  What a prompt was about, from its words and the tools that followed.
//

import Foundation

nonisolated enum WorkKind: UInt8, CaseIterable {
    case chat, coding, feature, debugging, refactoring, testing, git, build, research, planning, delegation, ideas

    var name: String {
        switch self {
        case .chat: return "chat"
        case .coding: return "coding"
        case .feature: return "feature"
        case .debugging: return "debugging"
        case .refactoring: return "refactoring"
        case .testing: return "testing"
        case .git: return "git"
        case .build: return "build"
        case .research: return "research"
        case .planning: return "planning"
        case .delegation: return "delegation"
        case .ideas: return "ideas"
        }
    }
}

/// A prompt and what its words say. The words themselves are not kept, so every answer the tools can
/// ask for later is worked out while the line is read.
nonisolated struct UsageTurn {
    var time: Double
    /// Its replies and tools run from here to where the next prompt's start
    var firstCall: Int32
    var firstTool: Int32
    /// When only the shell was used. 0 for no answer.
    var shell: UInt8 = 0
    /// When files were changed
    var edit: UInt8 = WorkKind.coding.rawValue
    /// When things were only looked up
    var look: UInt8 = WorkKind.research.rawValue
    /// When no tool was used
    var talk: UInt8 = 0

    init(time: Double, firstCall: Int, firstTool: Int, prompt: String = "") {
        self.time = time
        self.firstCall = Int32(firstCall)
        self.firstTool = Int32(firstTool)
        guard !prompt.isEmpty else { return }
        // A pasted log says nothing about what is asked
        var text = String(prompt.prefix(2_000))
        text.makeContiguousUTF8()

        shell = (Words.testing.isIn(text) ? .testing : Words.git.isIn(text) ? .git : Words.build.isIn(text) ? WorkKind.build : .chat).rawValue
        edit = (Words.first(of: [(Words.refactoring, .refactoring), (Words.feature, .feature), (Words.debugging, .debugging)], in: text)
            ?? .coding).rawValue
        if !Words.research.isIn(text), Words.debugging.isIn(text) { look = WorkKind.debugging.rawValue }
        if Words.ideas.isIn(text) {
            talk = WorkKind.ideas.rawValue
        } else if Words.research.isIn(text) {
            talk = WorkKind.research.rawValue
        } else if let kind = Words.first(of: [(Words.feature, .feature), (Words.debugging, .debugging)], in: text) {
            talk = kind.rawValue
        } else if Words.files.isIn(text) {
            talk = WorkKind.coding.rawValue
        }
    }

    func kind(_ tools: ToolsUsed) -> WorkKind {
        if tools.isEmpty { return WorkKind(rawValue: talk) ?? .chat }
        if tools.contains(.plan) { return .planning }
        if tools.contains(.agent) { return .delegation }
        if tools.contains(.edit) { return WorkKind(rawValue: edit) ?? .coding }
        if tools.contains(.shell) {
            if shell != 0, let kind = WorkKind(rawValue: shell) { return kind }
            return WorkKind(rawValue: tools.contains(.read) ? look : edit) ?? .coding
        }
        if !tools.isDisjoint(with: [.search, .mcp, .read]) { return WorkKind(rawValue: look) ?? .research }
        if tools.contains(.tasks) { return .planning }
        return WorkKind(rawValue: talk) ?? .chat
    }
}

/// The groups of tools a kind of work is told by
nonisolated struct ToolsUsed: OptionSet {
    let rawValue: UInt16

    static let edit = ToolsUsed(rawValue: 1)
    static let read = ToolsUsed(rawValue: 2)
    static let shell = ToolsUsed(rawValue: 4)
    static let search = ToolsUsed(rawValue: 8)
    static let mcp = ToolsUsed(rawValue: 16)
    static let agent = ToolsUsed(rawValue: 32)
    static let plan = ToolsUsed(rawValue: 64)
    static let tasks = ToolsUsed(rawValue: 128)

    static func of(_ tool: String) -> ToolsUsed {
        switch tool {
        case "Bash": return .shell
        case "Grep", "Glob": return .read
        case "WebSearch", "WebFetch": return .search
        case "EnterPlanMode", "ExitPlanMode": return .plan
        case "TodoWrite", "TaskCreate", "TaskUpdate", "TaskGet", "TaskList", "TaskOutput", "TaskStop": return .tasks
        default: return []
        }
    }
}

private nonisolated struct Words {
    private let expression: NSRegularExpression?

    private init(_ pattern: String) { expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) }

    func isIn(_ text: String) -> Bool { place(in: text) != nil }

    private func place(in text: String) -> Int? {
        expression?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.range.location
    }

    /// The one that comes first in the text, so "add error handling" is a feature and not a bug
    static func first(of candidates: [(Words, WorkKind)], in text: String) -> WorkKind? {
        candidates.compactMap { words, kind in words.place(in: text).map { ($0, kind) } }.min { $0.0 < $1.0 }?.1
    }

    static let testing = Words(#"\b(test|tests|pytest|vitest|jest|mocha|spec|coverage|qc)\b|تست"#)
    static let git = Words(#"\b(git|commit|push|pull request|merge|rebase|cherry-pick)\b|کامیت|پوش کن"#)
    static let build = Words(#"\b(npm run|npm publish|npm install|pnpm (?:build|dev|add|install)|pip install|docker|deploy|build|install|brew|release)\b|دیپلوی|بیلد|نصب"#)
    static let debugging = Words(#"\b(fix|bug|error|broken|failing|crash|issue|debug|traceback|exception|stack\s*trace|not\s+working|wrong|unexpected|status\s+code|404|500|401|403)\b|باگ|ارور|خطا|خراب|مشکل|فیکس|درستش کن|کار نمی"#)
    static let feature = Words(#"\b(add|create|implement|new|build|feature|introduce|set\s*up|scaffold|generate|make\s+(?:a|me|the)|write\s+(?:a|me|the))\b|اضافه|بساز|ایجاد|پیاده"#)
    static let refactoring = Words(#"\b(refactor|clean\s*up|rename|reorganize|simplify|extract|restructure|move|migrate|split)\b|تغییر نام|مرتب کن|ساده.?تر کن"#)
    static let ideas = Words(#"\b(brainstorm|idea|what\s+if|explore|think\s+about|approach|strategy|design|consider|how\s+should|what\s+would|opinion|suggest|recommend)\b|ایده|پیشنهاد|نظرت|به نظر"#)
    static let research = Words(#"\b(research|investigate|look\s+into|find\s+out|check|search|analyze|review|understand|explain|how\s+does|what\s+is|show\s+me|list|compare)\b|بررسی|چک کن|توضیح|پیدا کن|چیه|چیست|کجاست|داریم|چرا"#)
    static let files = Words(#"\.(py|js|ts|tsx|jsx|json|yaml|yml|toml|sql|sh|go|rs|java|rb|php|css|html|md|csv|xml|swift)\b|\b(execute|script|curl|endpoint|query|database)\b"#)
}
