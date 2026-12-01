import AgyUsageCore
import AppKit
import Foundation

let checkAntigravityOnce = CommandLine.arguments.contains("--check-once")
let checkCodexOnce = CommandLine.arguments.contains("--check-codex-once")

if checkAntigravityOnce || checkCodexOnce {
    let semaphore = DispatchSemaphore(value: 0)
    final class ExitStatusBox: @unchecked Sendable {
        var code: Int32 = 0
    }
    let exitBox = ExitStatusBox()

    Task.detached(priority: .userInitiated) {
        do {
            let provider: UsageProvider = checkCodexOnce ? .codex : .antigravity
            let snapshot: QuotaSnapshot
            switch provider {
            case .antigravity:
                snapshot = try await AgyRunner().fetchUsage(timeout: 30)
            case .codex:
                snapshot = try await CodexRunner().fetchUsage(timeout: 20)
            }
            try QuotaCacheStore(provider: provider).save(snapshot)

            let presentation = MenuBarFormatter.build(
                provider: provider,
                snapshot: snapshot,
                isLoading: false,
                loadingLabel: "Loading",
                customization: MenuBarCustomization()
            )
            print("Provider: \(provider.displayName)")
            print("Summary: \(presentation.plainTitle.isEmpty ? "(none)" : presentation.plainTitle)")
            for group in snapshot.groups {
                print("[\(group.name)]")
                for entry in group.entries {
                    let label = entry.windowType.shortLabel(rawLabel: entry.limitLabel)
                    let reset = UsageParser.formatResetDescription(entry: entry) ?? entry.resetAtRaw ?? "-"
                    print("  \(label): \(entry.remainingPercent)% (\(reset))")
                }
            }
            exitBox.code = 0
        } catch {
            let message = "Error: \(error.localizedDescription)\n"
            FileHandle.standardError.write(Data(message.utf8))
            exitBox.code = 1
        }
        semaphore.signal()
    }

    semaphore.wait()
    exit(exitBox.code)
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
