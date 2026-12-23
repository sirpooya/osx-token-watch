// swift-tools-version: 5.9
//
// Lightweight SwiftPM package for unit-testing pure functions extracted from
// the Xcode app target. The .xcodeproj remains the authoritative app build;
// this manifest exists only so contributors can run:
//
//     swift test
//
// against pure-function helpers without spinning up Xcode. Targets reference
// existing source files in place via `path:` + `sources:` — no duplication,
// no drift. As more pure code is extracted into focused files, add it to the
// TokenWatchCore target's `sources` and write tests in Tests/.
//
import PackageDescription

let package = Package(
    name: "TokenWatchTests",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "TokenWatchCore", targets: ["TokenWatchCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/facebook/zstd", from: "1.5.7")
    ],
    targets: [
        .target(
            name: "TokenWatchCore",
            dependencies: [.product(name: "libzstd", package: "zstd")],
            path: "TokenWatch",
            exclude: ["Resources"],
            sources: [
                "Models/ClaudeAPIResponseModels.swift",
                "Helpers/JWT.swift",
                "Helpers/CodexCLICredentials.swift",
                "Services/CodexOAuth/CodexCLIRenewal.swift",
                "Models/MonitoringMode.swift",
                "Models/ProviderType.swift",
                "Models/Account.swift",
                "Helpers/SmartRefreshPolicy.swift",
                "Services/AgentActivityWatcher.swift",
                "Services/OAuthTokenCache.swift",
                "Helpers/SensitiveDataRedactor.swift",
                "Helpers/ResetTimeChange.swift",
                "Helpers/UsageOutlook.swift",
                "Helpers/ServiceStatus.swift",
                "Services/Sessions/AgentSession.swift",
                "Services/Sessions/ProcessLookup.swift",
                "Helpers/NotificationDecisionEngine.swift",
                "Models/CodexUsageData.swift",
                "Services/Insights/ZstdFile.swift",
                "Services/Insights/ActivityLog.swift",
                "Services/Insights/WorkKind.swift",
                "Services/Insights/ShellCommand.swift",
                "Services/Insights/UsageLogFile.swift",
                "Services/Insights/UsageLogReader.swift",
                "Services/Insights/UsageLogIndex.swift",
                "Services/Insights/ModelPrices.swift",
                "Services/Insights/InsightsReport.swift",
                "Services/Insights/PanelUsage.swift",
                "Services/Insights/WasteFinder.swift",
                "Services/Insights/OutcomeFinder.swift",
                "Services/Insights/InsightsNotes.swift",
                "Services/Tools/Tool.swift",
                "Services/Tools/ToolSignIn.swift",
                "Services/Tools/ForeignKeychainItem.swift",
                "Services/Tools/CursorClient.swift",
                "Services/Tools/GeminiClient.swift",
                "Services/Tools/CopilotClient.swift"
            ]
        ),
        // What the app and its desktop widgets share
        .target(name: "TokenWatchShared", path: "TokenWatchShared", exclude: ["Marks.xcassets"]),
        .testTarget(
            name: "TokenWatchCoreTests",
            dependencies: ["TokenWatchCore", "TokenWatchShared", .product(name: "libzstd", package: "zstd")],
            path: "Tests/TokenWatchCoreTests"
        )
    ]
)
