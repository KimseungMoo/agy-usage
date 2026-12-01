import AgyUsageCore
import Foundation

@MainActor
final class UsageStore: ObservableObject {
    private static let showSummaryDefaultsKey = "AgyUsage.ShowSummaryInMenuBar"

    @Published private(set) var snapshot: QuotaSnapshot?
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var statusNotice: String?
    @Published private(set) var hotKey: HotKeySpec
    @Published private(set) var hotKeyMode: HotKeyMode = .unavailable
    @Published var showSummaryInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showSummaryInMenuBar, forKey: Self.showSummaryDefaultsKey)
        }
    }
    @Published var launchAtLogin: Bool
    @Published var showSettings: Bool = false
    @Published var isRecordingShortcut: Bool = false
    @Published private(set) var hotKeyError: String?
    @Published private(set) var now: Date = Date()

    private let policy = UsagePolicy(shortcutCooldown: 60, manualCooldown: 15)
    private let cacheStore: QuotaCacheStore
    private let runner: AgyRunner
    private let hotKeyManager: HotKeyManager
    private let launchAgentManager = LaunchAgentManager()
    private var activeTask: Task<Void, Never>?

    init(
        cacheStore: QuotaCacheStore = QuotaCacheStore(),
        runner: AgyRunner = AgyRunner(),
        hotKeyManager: HotKeyManager
    ) {
        self.cacheStore = cacheStore
        self.runner = runner
        self.hotKeyManager = hotKeyManager
        self.hotKey = hotKeyManager.currentSpec
        self.hotKeyMode = hotKeyManager.mode

        if UserDefaults.standard.object(forKey: Self.showSummaryDefaultsKey) == nil {
            self.showSummaryInMenuBar = true
        } else {
            self.showSummaryInMenuBar = UserDefaults.standard.bool(forKey: Self.showSummaryDefaultsKey)
        }

        self.launchAtLogin = launchAgentManager.isEnabled()
        // Load last cached snapshot only; never call `agy` automatically on launch.
        self.snapshot = cacheStore.load()

        hotKeyManager.onModeChanged = { [weak self] mode in
            self?.hotKeyMode = mode
        }
    }

    var needsAccessibilityPermission: Bool {
        hotKeyMode != .eventTap
    }

    var canManualRefresh: Bool {
        policy.decide(
            trigger: .manual,
            isInFlight: isLoading,
            lastFetchedAt: snapshot?.fetchedAt,
            now: now
        ) == .fetch
    }

    var menuBarTitle: String {
        guard showSummaryInMenuBar else { return "" }
        if isLoading {
            if let summary = snapshot?.menuBarSummary, !summary.isEmpty {
                return "\(summary) …"
            }
            return "조회중"
        }
        if let summary = snapshot?.menuBarSummary, !summary.isEmpty {
            return summary
        }
        return "agy"
    }

    var menuBarTooltip: String {
        if let snapshot {
            let age = UsageParser.formatRelativeAge(since: snapshot.fetchedAt, now: now)
            return "Antigravity Usage · \(age) (\(hotKey.displayString))"
        }
        return "Antigravity Usage · 단축키 \(hotKey.displayString)"
    }

    func tickNow() {
        now = Date()
        if let snapshot, !isLoading {
            let age = now.timeIntervalSince(snapshot.fetchedAt)
            if age >= policy.shortcutCooldown, statusNotice?.contains("캐시") == true {
                statusNotice = nil
            }
        }
    }

    func handleTrigger(_ trigger: RefreshTrigger) {
        now = Date()
        let decision = policy.decide(
            trigger: trigger,
            isInFlight: isLoading,
            lastFetchedAt: snapshot?.fetchedAt,
            now: now
        )

        switch decision {
        case .cacheOnly:
            if let snapshot, now.timeIntervalSince(snapshot.fetchedAt) >= policy.shortcutCooldown {
                statusNotice = nil
            }
        case .alreadyInFlight:
            statusNotice = "이미 사용량을 조회 중입니다"
        case .useCache(let remainingCooldown):
            let seconds = max(1, Int(ceil(remainingCooldown)))
            statusNotice = "방금 조회한 캐시 표시 중 (\(seconds)초 후 갱신)"
        case .fetch:
            startFetch()
        }
    }

    func updateHotKey(_ spec: HotKeySpec) {
        hotKey = spec
        hotKeyError = hotKeyManager.register(spec: spec)
    }

    func resetHotKeyToDefault() {
        updateHotKey(.defaultSpec)
    }

    func setRecordingShortcut(_ recording: Bool) {
        isRecordingShortcut = recording
        if recording {
            hotKeyManager.pause()
        } else {
            hotKeyError = hotKeyManager.resume()
        }
    }

    func applyInitialHotKeyRegistration() {
        hotKeyError = hotKeyManager.register(spec: hotKey)
        hotKeyMode = hotKeyManager.mode
    }

    func openAccessibilitySettings() {
        HotKeyManager.requestAccessibilityPermission(prompt: true)
        HotKeyManager.openAccessibilitySettings()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard enabled != launchAtLogin else { return }
        do {
            try launchAgentManager.setEnabled(enabled)
            launchAtLogin = launchAgentManager.isEnabled()
            statusNotice = enabled ? "로그인 시 자동 실행을 켰습니다" : "로그인 시 자동 실행을 껐습니다"
        } catch {
            launchAtLogin = launchAgentManager.isEnabled()
            statusNotice = "자동 실행 설정 실패: \(error.localizedDescription)"
        }
    }

    private func startFetch() {
        guard activeTask == nil else { return }

        isLoading = true
        errorMessage = nil
        statusNotice = nil

        activeTask = Task { [runner, cacheStore] in
            defer {
                self.isLoading = false
                self.activeTask = nil
                self.now = Date()
            }

            do {
                let fresh = try await runner.fetchUsage(timeout: 30)
                self.snapshot = fresh
                self.errorMessage = nil
                self.statusNotice = nil
                do {
                    try cacheStore.save(fresh)
                } catch {
                    self.statusNotice = "캐시 저장 실패: \(error.localizedDescription)"
                }
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }
}
