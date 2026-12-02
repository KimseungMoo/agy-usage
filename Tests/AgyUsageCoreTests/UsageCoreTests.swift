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

    @Test("Parses Codex JSON-RPC account/rateLimits/read payload")
    func parsesCodexRateLimits() throws {
        let json = """
        {"id":2,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":42,"windowDurationMins":300,"resetsAt":1796126196},"secondary":{"usedPercent":10,"windowDurationMins":10080,"resetsAt":1796358784}}}}
        """
        let data = Data(json.utf8)
        let fetchedAt = Date(timeIntervalSince1970: 1_796_114_254)
        let snapshot = try CodexRunner.parseRateLimitsResponse(data, fetchedAt: fetchedAt)

        #expect(snapshot.groups.count == 1)
        let codex = snapshot.groups[0]
        #expect(codex.name == "Codex")
        #expect(codex.shortCode.isEmpty)
        #expect(codex.entries.count == 2)
        #expect(codex.entries[0].windowType == .fiveHour)
        #expect(codex.entries[0].remainingPercent == 58)
        #expect(codex.entries[0].resetAtDate == Date(timeIntervalSince1970: 1_796_126_196))
        #expect(codex.entries[1].windowType == .weekly)
        #expect(codex.entries[1].remainingPercent == 90)
        #expect(codex.entries[1].resetAtDate == Date(timeIntervalSince1970: 1_796_358_784))
    }

    @Test("Executes mock codex app-server stdio handshake and parses response")
    func mockCodexRunner() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CodexRunnerTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let scriptURL = tempDir.appendingPathComponent("codex")
        let script = """
        #!/bin/sh
        while IFS= read -r line; do
          case "$line" in
            *'"id":1'*)
              echo '{"id":1,"result":{"userAgent":"mock/0.1"}}'
              ;;
            *'"id":2'*)
              echo '{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":25,"windowDurationMins":300,"resetsAt":1796126196},"secondary":{"usedPercent":5,"windowDurationMins":10080,"resetsAt":1796358784}}}}'
              ;;
          esac
        done
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let runner = CodexRunner(executableOverride: scriptURL)
        let snapshot = try await runner.fetchUsage(timeout: 5)
        #expect(snapshot.groups.count == 1)
        #expect(snapshot.groups[0].entries[0].remainingPercent == 75)
        #expect(snapshot.groups[0].entries[1].remainingPercent == 95)
    }

    @Test("Formats per-agent menu bar output and Option 1 warning highlights")
    func menuBarFormattingAndHighlights() throws {
        let agySnapshot = UsageParser.parse("""
        Quota:
        Gemini Models          Five Hour Limit Remaining  83%  2026-12-01 18:47 KST
        Claude and GPT models  Five Hour Limit Remaining  42%  2026-12-01 18:31 KST
        """)

        let codexJson = """
        {"id":2,"result":{"rateLimits":{"primary":{"usedPercent":42,"windowDurationMins":300,"resetsAt":1796126196},"secondary":{"usedPercent":85,"windowDurationMins":10080,"resetsAt":1796358784}}}}
        """
        let codexSnapshot = try CodexRunner.parseRateLimitsResponse(Data(codexJson.utf8))

        var custom = MenuBarCustomization()
        // Antigravity default: G83 C42, highlight off
        let agyDefault = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(agyDefault.plainTitle == "G83 C42")
        #expect(agyDefault.hasHighlightedSegment == false)
        #expect(agyDefault.iconHighlightLevel == .normal)

        // Antigravity custom: Gemini only + % sign
        custom.antigravity.showClaude = false
        custom.antigravity.showPercentSign = true
        let agyGeminiOnly = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(agyGeminiOnly.plainTitle == "G83%")

        // Antigravity lowest mode
        custom.antigravity.showClaude = true
        custom.antigravity.showPercentSign = false
        custom.antigravity.mode = .lowest
        #expect(
            MenuBarFormatter.build(
                provider: .antigravity,
                snapshot: agySnapshot,
                isLoading: false,
                loadingLabel: "Loading",
                customization: custom
            ).plainTitle == "C42"
        )

        // Codex default: 5h:58 w:15
        let codexDefault = MenuBarFormatter.build(
            provider: .codex,
            snapshot: codexSnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(codexDefault.plainTitle == "5h:58 w:15")

        // Codex 5h only + % sign
        custom.codex.showWeekly = false
        custom.codex.showPercentSign = true
        #expect(
            MenuBarFormatter.build(
                provider: .codex,
                snapshot: codexSnapshot,
                isLoading: false,
                loadingLabel: "Loading",
                customization: custom
            ).plainTitle == "5h 58%"
        )

        // Codex w only without %
        custom.codex.showFiveHour = false
        custom.codex.showWeekly = true
        custom.codex.showPercentSign = false
        #expect(
            MenuBarFormatter.build(
                provider: .codex,
                snapshot: codexSnapshot,
                isLoading: false,
                loadingLabel: "Loading",
                customization: custom
            ).plainTitle == "w:15"
        )

        // Codex lowest + Option 1 warning highlight on (>50% normal, 21-50% warning, <=20% danger)
        custom.codex.showFiveHour = true
        custom.codex.showWeekly = true
        custom.highlightWarningEnabled = true

        let agyHighlighted = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(agyHighlighted.segments[0].highlightLevel == .warning) // C42

        custom.antigravity.mode = .items
        let agyItemsHighlighted = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(agyItemsHighlighted.segments[0].highlightLevel == .normal)  // G83
        #expect(agyItemsHighlighted.segments[1].highlightLevel == .warning) // C42
        #expect(agyItemsHighlighted.iconHighlightLevel == .warning)

        let codexHighlighted = MenuBarFormatter.build(
            provider: .codex,
            snapshot: codexSnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(codexHighlighted.segments[0].highlightLevel == .normal) // 5h:58
        #expect(codexHighlighted.segments[1].highlightLevel == .danger) // w:15
        #expect(codexHighlighted.iconHighlightLevel == .danger)

        // Icon-only preserves worst highlight level on icon
        custom.codex.mode = .iconOnly
        let codexIconOnly = MenuBarFormatter.build(
            provider: .codex,
            snapshot: codexSnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(codexIconOnly.isIconOnly == true)
        #expect(codexIconOnly.plainTitle == "")
        #expect(codexIconOnly.iconHighlightLevel == .danger)
    }

    @Test("Propagates baseColorPreset and decodes legacy MenuBarCustomization safely")
    func menuBarBaseColorPresetsAndLegacyDecode() throws {
        let agySnapshot = UsageParser.parse("""
        Quota:
        Gemini Models          Five Hour Limit Remaining  83%  2026-12-01 18:47 KST
        Claude and GPT models  Five Hour Limit Remaining  86%  2026-12-01 18:31 KST
        """)

        for preset in MenuBarBaseColorPreset.allCases {
            var custom = MenuBarCustomization(baseColorPreset: preset)

            let normal = MenuBarFormatter.build(
                provider: .antigravity,
                snapshot: agySnapshot,
                isLoading: false,
                loadingLabel: "Loading",
                customization: custom
            )
            #expect(normal.baseColorPreset == preset)

            let empty = MenuBarFormatter.build(
                provider: .codex,
                snapshot: nil,
                isLoading: false,
                loadingLabel: "Loading",
                customization: custom
            )
            #expect(empty.baseColorPreset == preset)

            custom.antigravity.mode = .iconOnly
            let iconOnly = MenuBarFormatter.build(
                provider: .antigravity,
                snapshot: agySnapshot,
                isLoading: false,
                loadingLabel: "Loading",
                customization: custom
            )
            #expect(iconOnly.baseColorPreset == preset)
        }

        // Encodes and decodes baseColorPreset cleanly
        let original = MenuBarCustomization(
            antigravity: AntigravityMenuBarConfig(mode: .lowest, showGemini: true, showClaude: false, showPercentSign: true),
            codex: CodexMenuBarConfig(mode: .items, showFiveHour: false, showWeekly: true, showPercentSign: false),
            baseColorPreset: .emerald,
            highlightWarningEnabled: true
        )
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(MenuBarCustomization.self, from: encoded)
        #expect(decoded == original)

        // Legacy JSON missing `baseColorPreset` defaults cleanly to `.system`
        let legacyJSON = """
        {
          "antigravity": {"mode": "lowest", "showGemini": true, "showClaude": false, "showPercentSign": true},
          "codex": {"mode": "items", "showFiveHour": true, "showWeekly": false, "showPercentSign": false},
          "highlightWarningEnabled": true
        }
        """
        let legacyDecoded = try JSONDecoder().decode(MenuBarCustomization.self, from: Data(legacyJSON.utf8))
        #expect(legacyDecoded.baseColorPreset == .system)
        #expect(legacyDecoded.antigravity.mode == .lowest)
        #expect(legacyDecoded.antigravity.showClaude == false)
        #expect(legacyDecoded.antigravity.showPercentSign == true)
        #expect(legacyDecoded.codex.showWeekly == false)
        #expect(legacyDecoded.highlightWarningEnabled == true)
    }

    @Test("Classifies authentication errors without false positives on generic messages")
    func classifiesAuthenticationErrors() {
        #expect(UsageFailureClassifier.isAuthenticationError("codex account authentication required to read rate limits"))
        #expect(UsageFailureClassifier.isAuthenticationError("Not logged in. Please run `codex login`."))
        #expect(UsageFailureClassifier.isAuthenticationError("HTTP 401 Unauthorized"))
        #expect(UsageFailureClassifier.isAuthenticationError("OAuth session expired; please sign in again"))
        #expect(UsageFailureClassifier.isAuthenticationError("로그인이 필요합니다"))
        #expect(UsageFailureClassifier.isAuthenticationError("인증이 필요합니다. 다시 로그인해 주세요."))

        // Should NOT match generic words like bare auth / login / token
        #expect(!UsageFailureClassifier.isAuthenticationError("Unexpected token at line 3 in JSON"))
        #expect(!UsageFailureClassifier.isAuthenticationError("Max output tokens exceeded"))
        #expect(!UsageFailureClassifier.isAuthenticationError("Connection reset by peer during auth handshake"))
        #expect(!UsageFailureClassifier.isAuthenticationError("Failed to parse login configuration file"))
        #expect(!UsageFailureClassifier.isAuthenticationError(""))
    }

    @Test("Parses Codex JSON-RPC authentication error into authenticationRequired")
    func parsesCodexAuthError() {
        let json = #"{"error":{"code":-32600,"message":"codex account authentication required to read rate limits"},"id":2}"#
        let data = Data(json.utf8)

        #expect(throws: CodexRunnerError.authenticationRequired(detail: "codex account authentication required to read rate limits")) {
            _ = try CodexRunner.parseRateLimitsResponse(data)
        }

        let genericJson = #"{"error":{"code":-32603,"message":"internal timeout"},"id":2}"#
        #expect(throws: CodexRunnerError.invalidResponse("internal timeout")) {
            _ = try CodexRunner.parseRateLimitsResponse(Data(genericJson.utf8))
        }
    }

    @Test("Classifies mock agy exit codes and outputs into failure kinds")
    func mockAgyFailureClassification() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgyFailureTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        func makeScript(named name: String, body: String) throws -> URL {
            let url = tempDir.appendingPathComponent(name)
            try body.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            return url
        }

        // 1. Exit 0 with login message -> authenticationRequired
        let exit0Auth = try makeScript(named: "agy-exit0-auth", body: """
        #!/bin/sh
        echo "Not logged in. Please sign in by running agy."
        """)
        await #expect(throws: AgyRunnerError.authenticationRequired(detail: "Not logged in. Please sign in by running agy.")) {
            _ = try await AgyRunner(executableOverride: exit0Auth).fetchUsage(timeout: 5)
        }

        // 2. Exit 0 with non-quota unrecognized output -> unrecognizedOutput
        let exit0Unknown = try makeScript(named: "agy-exit0-unknown", body: """
        #!/bin/sh
        echo "Unexpected server banner without quota table"
        """)
        await #expect(throws: AgyRunnerError.unrecognizedOutput(output: "Unexpected server banner without quota table")) {
            _ = try await AgyRunner(executableOverride: exit0Unknown).fetchUsage(timeout: 5)
        }

        // 3. Non-zero exit with auth error -> authenticationRequired
        let exit1Auth = try makeScript(named: "agy-exit1-auth", body: """
        #!/bin/sh
        echo "Error: Authentication required (token expired)" >&2
        exit 1
        """)
        await #expect(throws: AgyRunnerError.authenticationRequired(detail: "Error: Authentication required (token expired)")) {
            _ = try await AgyRunner(executableOverride: exit1Auth).fetchUsage(timeout: 5)
        }

        // 4. Non-zero exit with generic error -> nonZeroExit
        let exit1Generic = try makeScript(named: "agy-exit1-generic", body: """
        #!/bin/sh
        echo "Temporary gateway failure" >&2
        exit 2
        """)
        await #expect(throws: AgyRunnerError.nonZeroExit(code: 2, stderr: "Temporary gateway failure")) {
            _ = try await AgyRunner(executableOverride: exit1Generic).fetchUsage(timeout: 5)
        }
    }

    @Test("Preserves menu bar width while loading without ellipsis suffix")
    func menuBarLoadingPresentation() {
        let agySnapshot = UsageParser.parse("""
        Quota:
        Gemini Models          Five Hour Limit Remaining  83%  2026-12-01 18:47 KST
        Claude and GPT models  Five Hour Limit Remaining  42%  2026-12-01 18:31 KST
        """)

        var custom = MenuBarCustomization()
        let loadingItems = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: true,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(loadingItems.plainTitle == "G83 C42")
        #expect(loadingItems.isLoading == true)
        #expect(loadingItems.isIconOnly == false)

        let idleItems = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: false,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(idleItems.plainTitle == "G83 C42")
        #expect(idleItems.isLoading == false)

        custom.antigravity.mode = .iconOnly
        let loadingIconOnly = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: agySnapshot,
            isLoading: true,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(loadingIconOnly.plainTitle == "")
        #expect(loadingIconOnly.isIconOnly == true)
        #expect(loadingIconOnly.isLoading == true)

        custom.antigravity.mode = .items
        let loadingEmpty = MenuBarFormatter.build(
            provider: .antigravity,
            snapshot: nil,
            isLoading: true,
            loadingLabel: "Loading",
            customization: custom
        )
        #expect(loadingEmpty.plainTitle == "Loading")
        #expect(loadingEmpty.isLoading == true)
    }
}
