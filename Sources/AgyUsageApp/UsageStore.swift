import AgyUsageCore
import Foundation

enum StatusNoticeKind: Equatable {
    case alreadyInFlight
    case cooldownCache(seconds: Int)
    case launchAtLoginEnabled
    case launchAtLoginDisabled
    case launchAtLoginFailed(String)
    case launchAtLoginExecutableMissing(String)
    case launchAtLoginLaunchctlFailed(code: Int32, stderr: String)
    case cacheSaveFailed(String)
}

@MainActor
final class UsageStore: ObservableObject {
    private static let showSummaryDefaultsKey = "AgyUsage.ShowSummaryInMenuBar"
    private static let languageDefaultsKey = "AgyUsage.AppLanguage"

    @Published private(set) var snapshot: QuotaSnapshot?
    @Published private(set) var isLoading: Bool = false
    @Published private var lastFetchError: Error?
    @Published private var statusNoticeKind: StatusNoticeKind?
    @Published private(set) var hotKey: HotKeySpec
    @Published private(set) var hotKeyMode: HotKeyMode = .unavailable
    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageDefaultsKey)
        }
    }
    @Published var showSummaryInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showSummaryInMenuBar, forKey: Self.showSummaryDefaultsKey)
        }
    }
    @Published var launchAtLogin: Bool
    @Published var showSettings: Bool = false
    @Published var isRecordingShortcut: Bool = false
    @Published private var hotKeyRegistrationError: HotKeyRegistrationError?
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

        if let rawLang = UserDefaults.standard.string(forKey: Self.languageDefaultsKey),
           let savedLang = AppLanguage(rawValue: rawLang)
        {
            self.language = savedLang
        } else {
            self.language = AppLanguage.systemDefault()
        }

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

    var strings: AppStrings {
        AppStrings(language: language)
    }

    var errorMessage: String? {
        guard let lastFetchError else { return nil }
        if let runnerError = lastFetchError as? AgyRunnerError {
            return runnerError.localizedMessage(for: language)
        }
        return lastFetchError.localizedDescription
    }

    var hotKeyError: String? {
        guard let hotKeyRegistrationError else { return nil }
        return strings.hotKeyRegistrationFailed(
            spec: hotKeyRegistrationError.spec,
            status: hotKeyRegistrationError.status
        )
    }

    var statusNotice: String? {
        guard let statusNoticeKind else { return nil }
        switch statusNoticeKind {
        case .alreadyInFlight:
            return strings.alreadyInFlightNotice
        case .cooldownCache(let seconds):
            return strings.cooldownCacheNotice(seconds: seconds)
        case .launchAtLoginEnabled:
            return strings.launchAtLoginEnabledNotice
        case .launchAtLoginDisabled:
            return strings.launchAtLoginDisabledNotice
        case .launchAtLoginFailed(let detail):
            return strings.launchAtLoginFailedNotice(detail: detail)
        case .launchAtLoginExecutableMissing(let path):
            let msg = LaunchAgentError.executableMissing(path).localizedMessage(for: language)
            return strings.launchAtLoginFailedNotice(detail: msg)
        case .launchAtLoginLaunchctlFailed(let code, let stderr):
            let msg = LaunchAgentError.launchctlFailed(code: code, stderr: stderr).localizedMessage(for: language)
            return strings.launchAtLoginFailedNotice(detail: msg)
        case .cacheSaveFailed(let detail):
            return strings.cacheSaveFailedNotice(detail: detail)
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
            return strings.loadingShort
        }
        if let summary = snapshot?.menuBarSummary, !summary.isEmpty {
            return summary
        }
        return "agy"
    }

    var menuBarTooltip: String {
        if let snapshot {
            let age = UsageParser.formatRelativeAge(since: snapshot.fetchedAt, now: now, language: language)
            return strings.menuBarTooltip(age: age, hotKey: hotKey.displayString)
        }
        return strings.menuBarTooltipEmpty(hotKey: hotKey.displayString)
    }

    func tickNow() {
        now = Date()
        if let snapshot, !isLoading {
            let age = now.timeIntervalSince(snapshot.fetchedAt)
            if age >= policy.shortcutCooldown, case .cooldownCache = statusNoticeKind {
                statusNoticeKind = nil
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
            if let snapshot, now.timeIntervalSince(snapshot.fetchedAt) >= policy.shortcutCooldown,
               case .cooldownCache = statusNoticeKind
            {
                statusNoticeKind = nil
            }
        case .alreadyInFlight:
            statusNoticeKind = .alreadyInFlight
        case .useCache(let remainingCooldown):
            let seconds = max(1, Int(ceil(remainingCooldown)))
            statusNoticeKind = .cooldownCache(seconds: seconds)
        case .fetch:
            startFetch()
        }
    }

    func updateHotKey(_ spec: HotKeySpec) {
        hotKey = spec
        hotKeyRegistrationError = hotKeyManager.register(spec: spec)
    }

    func resetHotKeyToDefault() {
        updateHotKey(.defaultSpec)
    }

    func setRecordingShortcut(_ recording: Bool) {
        isRecordingShortcut = recording
        if recording {
            hotKeyManager.pause()
        } else {
            hotKeyRegistrationError = hotKeyManager.resume()
        }
    }

    func applyInitialHotKeyRegistration() {
        hotKeyRegistrationError = hotKeyManager.register(spec: hotKey)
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
            statusNoticeKind = enabled ? .launchAtLoginEnabled : .launchAtLoginDisabled
        } catch let error as LaunchAgentError {
            launchAtLogin = launchAgentManager.isEnabled()
            switch error {
            case .executableMissing(let path):
                statusNoticeKind = .launchAtLoginExecutableMissing(path)
            case .launchctlFailed(let code, let stderr):
                statusNoticeKind = .launchAtLoginLaunchctlFailed(code: code, stderr: stderr)
            }
        } catch {
            launchAtLogin = launchAgentManager.isEnabled()
            statusNoticeKind = .launchAtLoginFailed(error.localizedDescription)
        }
    }

    private func startFetch() {
        guard activeTask == nil else { return }

        isLoading = true
        lastFetchError = nil
        statusNoticeKind = nil

        activeTask = Task { [runner, cacheStore] in
            defer {
                self.isLoading = false
                self.activeTask = nil
                self.now = Date()
            }

            do {
                let fresh = try await runner.fetchUsage(timeout: 30)
                self.snapshot = fresh
                self.lastFetchError = nil
                self.statusNoticeKind = nil
                do {
                    try cacheStore.save(fresh)
                } catch {
                    self.statusNoticeKind = .cacheSaveFailed(error.localizedDescription)
                }
            } catch {
                self.lastFetchError = error
            }
        }
    }
}
