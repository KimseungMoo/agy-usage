import AgyUsageCore
import AppKit
import Foundation

if CommandLine.arguments.contains("--check-once") {
    let semaphore = DispatchSemaphore(value: 0)
    final class ExitStatusBox: @unchecked Sendable {
        var code: Int32 = 0
    }
    let exitBox = ExitStatusBox()

    Task.detached(priority: .userInitiated) {
        do {
            let runner = AgyRunner()
            let snapshot = try await runner.fetchUsage(timeout: 30)
            try QuotaCacheStore().save(snapshot)

            print("Summary: \(snapshot.menuBarSummary.isEmpty ? "(none)" : snapshot.menuBarSummary)")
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
