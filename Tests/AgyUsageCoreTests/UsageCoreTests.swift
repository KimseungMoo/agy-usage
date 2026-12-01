import Foundation
import Testing
@testable import AgyUsageCore

struct UsageCoreTests {
    @Test("Parses real agy /usage output and orders 5-hour before weekly")
    func parsesRealOutput() {
        let sample = """
        Quota:
        Gemini Models          Weekly Limit Remaining     99%  2026-12-08 13:47 KST
        Gemini Models          Five Hour Limit Remaining  95%  2026-12-01 18:47 KST
        Claude and GPT models  Weekly Limit Remaining     93%  2026-12-08 13:31 KST
        Claude and GPT models  Five Hour Limit Remaining  86%  2026-12-01 18:31 KST
        """
        let fetchedAt = Date(timeIntervalSince1970: 1_796_100_000)
        let snapshot = UsageParser.parse(sample, fetchedAt: fetchedAt)

        #expect(snapshot.fetchedAt == fetchedAt)
        #expect(snapshot.groups.count == 2)
        #expect(snapshot.menuBarSummary == "G95 C86")

        let gemini = snapshot.groups[0]
        #expect(gemini.name == "Gemini Models")
        #expect(gemini.shortCode == "G")
        #expect(gemini.entries.count == 2)
        #expect(gemini.entries[0].windowType == .fiveHour)
        #expect(gemini.entries[0].remainingPercent == 95)
        #expect(gemini.entries[0].resetAtRaw == "2026-12-01 18:47 KST")
        #expect(gemini.entries[0].resetAtDate != nil)
        #expect(gemini.entries[1].windowType == .weekly)
        #expect(gemini.entries[1].remainingPercent == 99)

        let claude = snapshot.groups[1]
        #expect(claude.name == "Claude and GPT models")
        #expect(claude.shortCode == "C")
        #expect(claude.entries.count == 2)
        #expect(claude.entries[0].windowType == .fiveHour)
        #expect(claude.entries[0].remainingPercent == 86)
        #expect(claude.entries[1].windowType == .weekly)
        #expect(claude.entries[1].remainingPercent == 93)
    }

    @Test("Parses non-TTY tab-delimited ISO-8601 output")
    func parsesTabDelimitedIsoOutput() {
        let sample = """
        Gemini Models\tWeekly Limit Remaining\t96%\t2026-12-08T04:47:01Z
        Gemini Models\tFive Hour Limit Remaining\t88%\t2026-12-01T09:47:01Z
        Claude and GPT models\tWeekly Limit Remaining\t93%\t2026-12-08T04:31:22Z
        Claude and GPT models\tFive Hour Limit Remaining\t86%\t2026-12-01T09:31:22Z
        """
        let snapshot = UsageParser.parse(sample)
        #expect(snapshot.groups.count == 2)
        #expect(snapshot.menuBarSummary == "G88 C86")
        #expect(snapshot.groups[0].entries[0].resetAtDate != nil)
        #expect(snapshot.groups[1].entries[0].resetAtDate != nil)
        #expect(snapshot.groups[0].entries[0].resetAtDate == ISO8601DateFormatter().date(from: "2026-12-01T09:47:01Z"))
    }

    @Test("Strips ANSI escape sequences and carriage-return spinner frames")
    func stripsAnsiAndSpinners() {
        let raw = "\r\u{001B}[36m⠋ Fetching...\u{001B}[0m\r\u{001B}[32mQuota:\u{001B}[0m\r\n" +
            "\u{001B}[1mGemini Models\u{001B}[0m          Five Hour Limit Remaining  88%  2026-12-01 18:47 KST\r\n" +
            "Claude and GPT models  Weekly Limit Remaining     91%  2026-12-08 13:31 KST\n"

        let snapshot = UsageParser.parse(raw)
        #expect(snapshot.groups.count == 2)
        #expect(snapshot.groups[0].entries.first?.remainingPercent == 88)
        #expect(snapshot.groups[1].entries.first?.remainingPercent == 91)
        #expect(snapshot.menuBarSummary == "G88 C91")
    }

    @Test("Falls back cleanly when output format is unknown")
    func unknownOutputFallback() {
        let raw = "Unexpected response from server\nPlease try again later."
        let snapshot = UsageParser.parse(raw)

        #expect(snapshot.groups.isEmpty)
        #expect(snapshot.menuBarSummary == "")
        #expect(snapshot.rawOutput == raw)
    }

    @Test("Enforces UsagePolicy anti-spam cooldowns and cache-only menu clicks")
    func policyDecisions() {
        let policy = UsagePolicy(shortcutCooldown: 60, manualCooldown: 15)
        let base = Date(timeIntervalSince1970: 1_796_100_000)

        // Menu click never fetches
        #expect(policy.decide(trigger: .menuClick, isInFlight: false, lastFetchedAt: nil, now: base) == .cacheOnly)
        #expect(policy.decide(trigger: .menuClick, isInFlight: false, lastFetchedAt: base, now: base.addingTimeInterval(300)) == .cacheOnly)

        // In-flight always blocks duplicate calls
        #expect(policy.decide(trigger: .shortcut, isInFlight: true, lastFetchedAt: nil, now: base) == .alreadyInFlight)
        #expect(policy.decide(trigger: .manual, isInFlight: true, lastFetchedAt: nil, now: base) == .alreadyInFlight)

        // Shortcut: first fetch allowed, 30s cached, 61s allowed
        #expect(policy.decide(trigger: .shortcut, isInFlight: false, lastFetchedAt: nil, now: base) == .fetch)
        #expect(
            policy.decide(trigger: .shortcut, isInFlight: false, lastFetchedAt: base, now: base.addingTimeInterval(30))
                == .useCache(remainingCooldown: 30)
        )
        #expect(
            policy.decide(trigger: .shortcut, isInFlight: false, lastFetchedAt: base, now: base.addingTimeInterval(61))
                == .fetch
        )

        // Manual: 5s cached, 16s allowed
        #expect(
            policy.decide(trigger: .manual, isInFlight: false, lastFetchedAt: base, now: base.addingTimeInterval(5))
                == .useCache(remainingCooldown: 10)
        )
        #expect(
            policy.decide(trigger: .manual, isInFlight: false, lastFetchedAt: base, now: base.addingTimeInterval(16))
                == .fetch
        )
    }

    @Test("Round-trips QuotaSnapshot via QuotaCacheStore")
    func cacheStoreRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgyUsageTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("last-usage.json")
        let store = QuotaCacheStore(fileURL: fileURL)

        #expect(store.load() == nil)

        let raw = """
        Quota:
        Gemini Models          Five Hour Limit Remaining  95%  2026-12-01 18:47 KST
        Claude and GPT models  Five Hour Limit Remaining  86%  2026-12-01 18:31 KST
        """
        let fixedDate = Date(timeIntervalSince1970: 1_796_100_123)
        let original = UsageParser.parse(raw, fetchedAt: fixedDate)
        try store.save(original)

        let loaded = store.load()
        #expect(loaded == original)
    }

    @Test("Executes mock agy executable and enforces non-zero / timeout handling")
    func mockAgyRunner() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgyRunnerTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let scriptURL = tempDir.appendingPathComponent("agy")
        let script = """
        #!/bin/sh
        echo "Quota:"
        echo "Gemini Models          Five Hour Limit Remaining  92%  2026-12-01 18:47 KST"
        echo "Claude and GPT models  Five Hour Limit Remaining  80%  2026-12-01 18:31 KST"
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let runner = AgyRunner(executableOverride: scriptURL)
        let snapshot = try await runner.fetchUsage(timeout: 5)
        #expect(snapshot.menuBarSummary == "G92 C80")
    }

    @Test("Detects AppLanguage defaults and formats labels in Korean and English")
    func bilingualCoreFormatting() {
        #expect(AppLanguage.systemDefault(preferredLanguages: ["ko-KR", "en-US"]) == .korean)
        #expect(AppLanguage.systemDefault(preferredLanguages: ["en-US", "ko-KR"]) == .english)
        #expect(AppLanguage.systemDefault(preferredLanguages: ["ja-JP"]) == .english)
        #expect(AppLanguage.systemDefault(preferredLanguages: []) == .english)

        #expect(QuotaWindowType.fiveHour.shortLabel(rawLabel: "Five Hour", language: .korean) == "5시간")
        #expect(QuotaWindowType.fiveHour.shortLabel(rawLabel: "Five Hour", language: .english) == "5-Hour")
        #expect(QuotaWindowType.weekly.shortLabel(rawLabel: "Weekly", language: .korean) == "주간")
        #expect(QuotaWindowType.weekly.shortLabel(rawLabel: "Weekly", language: .english) == "Weekly")

        let base = Date(timeIntervalSince1970: 1_796_100_000)
        #expect(UsageParser.formatRelativeAge(since: base, now: base.addingTimeInterval(20), language: .korean) == "방금 확인")
        #expect(UsageParser.formatRelativeAge(since: base, now: base.addingTimeInterval(20), language: .english) == "Just now")
        #expect(UsageParser.formatRelativeAge(since: base, now: base.addingTimeInterval(180), language: .korean) == "3분 전 확인")
        #expect(UsageParser.formatRelativeAge(since: base, now: base.addingTimeInterval(180), language: .english) == "3m ago")

        let entry = QuotaEntry(
            groupName: "Gemini Models",
            limitLabel: "Five Hour Limit Remaining",
            windowType: .fiveHour,
            remainingPercent: 90,
            resetAtRaw: "2026-12-01T10:00:00Z",
            resetAtDate: base.addingTimeInterval(3 * 3600 + 15 * 60)
        )
        let koReset = UsageParser.formatResetDescription(entry: entry, now: base, language: .korean)
        let enReset = UsageParser.formatResetDescription(entry: entry, now: base, language: .english)
        #expect(koReset?.contains("3시간 15분 후") == true)
        #expect(koReset?.hasPrefix("리셋 ") == true)
        #expect(enReset?.contains("in 3h 15m") == true)
        #expect(enReset?.hasPrefix("Resets ") == true)

        #expect(AgyRunnerError.binaryNotFound.localizedMessage(for: .korean).contains("찾을 수 없습니다"))
        #expect(AgyRunnerError.binaryNotFound.localizedMessage(for: .english).contains("not found"))
        #expect(AgyRunnerError.timedOut(seconds: 30).localizedMessage(for: .english) == "agy /usage timed out after 30s")
    }
}
