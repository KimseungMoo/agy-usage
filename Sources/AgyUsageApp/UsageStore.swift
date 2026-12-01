import AgyUsageCore
import AppKit
import Foundation

enum SettingsTab: String, CaseIterable {
    case general
    case menuBar
}

struct UsageErrorPresentation: Equatable {
    let provider: UsageProvider
    let kind: UsageFailureKind
    let title: String
    let summary: String
    let suggestedCommand: String?
    let technicalDetail: String?
    let isWarningTone: Bool
}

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
    private static let legacyShowSummaryDefaultsKey = "AgyUsage.ShowSummaryInMenuBar"
    private static let languageDefaultsKey = "AgyUsage.AppLanguage"
    private static let selectedProviderDefaultsKey = "AgyUsage.SelectedProvider"
    private static let menuBarCustomizationDefaultsKey = "AgyUsage.MenuBarCustomization"

    @Published var selectedProvider: UsageProvider {
        didSet {
            UserDefaults.standard.set(selectedProvider.rawValue, forKey: Self.selectedProviderDefaultsKey)
        }
    }
    @Published var menuBarCustomization: MenuBarCustomization {
        didSet {
            if let data = try? JSONEncoder().encode(menuBarCustomization) {
                UserDefaults.standard.set(data, forKey: Self.menuBarCustomizationDefaultsKey)
            }
        }
    }
    @Published private var snapshots: [UsageProvider: QuotaSnapshot] = [:]
    @Published private var loadingProviders: Set<UsageProvider> = []
    @Published private var fetchErrors: [UsageProvider: Error] = [:]
    @Published private var noticeKinds: [UsageProvider: StatusNoticeKind] = [:]
    @Published private(set) var hotKey: HotKeySpec
    @Published private(set) var hotKeyMode: HotKeyMode = .unavailable
    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageDefaultsKey)
        }
    }
    @Published var launchAtLogin: Bool
    @Published var showSettings: Bool = false
    @Published var settingsTab: SettingsTab = .general
    @Published var isRecordingShortcut: Bool = false
    @Published private var hotKeyRegistrationError: HotKeyRegistrationError?
    @Published private(set) var now: Date = Date()

    private let policy = UsagePolicy(shortcutCooldown: 60, manualCooldown: 15)
    private let cacheStores: [UsageProvider: QuotaCacheStore]
    private let agyRunner: AgyRunner
    private let codexRunner: CodexRunner
    private let hotKeyManager: HotKeyManager
    private let launchAgentManager = LaunchAgentManager()
    private var activeTasks: [UsageProvider: Task<Void, Never>] = [:]

    init(
        agyRunner: AgyRunner = AgyRunner(),
        codexRunner: CodexRunner = CodexRunner(),
        hotKeyManager: HotKeyManager
    ) {
        self.agyRunner = agyRunner
        self.codexRunner = codexRunner
        self.hotKeyManager = hotKeyManager
        self.hotKey = hotKeyManager.currentSpec
        self.hotKeyMode = hotKeyManager.mode
        self.cacheStores = [
            .antigravity: QuotaCacheStore(provider: .antigravity),
            .codex: QuotaCacheStore(provider: .codex),
        ]

        if let rawProvider = UserDefaults.standard.string(forKey: Self.selectedProviderDefaultsKey),
           let savedProvider = UsageProvider(rawValue: rawProvider)
        {
            self.selectedProvider = savedProvider
        } else {
            self.selectedProvider = .antigravity
        }

        if let data = UserDefaults.standard.data(forKey: Self.menuBarCustomizationDefaultsKey),
           let decoded = try? JSONDecoder().decode(MenuBarCustomization.self, from: data)
        {
            self.menuBarCustomization = decoded
        } else {
            var initial = MenuBarCustomization()
            if UserDefaults.standard.object(forKey: Self.legacyShowSummaryDefaultsKey) != nil,
               UserDefaults.standard.bool(forKey: Self.legacyShowSummaryDefaultsKey) == false
            {
                initial.antigravity.mode = .iconOnly
            }
            self.menuBarCustomization = initial
        }

        if let rawLang = UserDefaults.standard.string(forKey: Self.languageDefaultsKey),
           let savedLang = AppLanguage(rawValue: rawLang)
        {
            self.language = savedLang
        } else {
            self.language = AppLanguage.systemDefault()
        }

        self.launchAtLogin = launchAgentManager.isEnabled()

        // Load last cached snapshots only; never invoke CLI tools automatically on launch.
        for provider in UsageProvider.allCases {
            if let cached = cacheStores[provider]?.load() {
                self.snapshots[provider] = cached
            }
        }

        hotKeyManager.onModeChanged = { [weak self] mode in
            self?.hotKeyMode = mode
        }
    }

    var strings: AppStrings {
        AppStrings(language: language)
    }

    var snapshot: QuotaSnapshot? {
        snapshots[selectedProvider]
    }

    var isLoading: Bool {
        loadingProviders.contains(selectedProvider)
    }

    func isLoading(provider: UsageProvider) -> Bool {
        loadingProviders.contains(provider)
    }

    func hasSnapshot(provider: UsageProvider) -> Bool {
        snapshots[provider] != nil
    }

    var errorMessage: String? {
        errorPresentation?.summary
    }

    var errorPresentation: UsageErrorPresentation? {
        let provider = selectedProvider
        guard let err = fetchErrors[provider] else { return nil }

        let kind: UsageFailureKind
        var timeoutSeconds: Int?
        var exitCode: Int32?
        var detail: String?

        if let agyError = err as? AgyRunnerError {
            kind = agyError.failureKind
            switch agyError {
            case .timedOut(let seconds):
                timeoutSeconds = seconds
            case .nonZeroExit(let code, _):
                exitCode = code
            case .binaryNotFound:
                detail = [
                    "~/.local/bin/agy",
                    "~/.gemini/antigravity-cli/bin/agy",
                    "/opt/homebrew/bin/agy",
                    "/usr/local/bin/agy",
                ].joined(separator: "\n")
            default:
                detail = agyError.technicalDetail
            }
        } else if let codexError = err as? CodexRunnerError {
            kind = codexError.failureKind
            switch codexError {
            case .timedOut(let seconds):
                timeoutSeconds = seconds
            case .nonZeroExit(let code, _):
                exitCode = code
            case .binaryNotFound:
                detail = [
                    "~/.local/bin/codex",
                    "/opt/homebrew/bin/codex",
                    "/usr/local/bin/codex",
                    "~/.npm-global/bin/codex",
                    "~/.bun/bin/codex",
                    "~/.volta/bin/codex",
                ].joined(separator: "\n")
            default:
                detail = codexError.technicalDetail
            }
        } else {
            kind = .commandFailed
            let localized = err.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            detail = localized.isEmpty ? nil : localized
        }

        let suggestedCommand: String? = if kind == .authenticationRequired {
            provider == .antigravity ? "agy" : "codex login"
        } else {
            nil
        }

        return UsageErrorPresentation(
            provider: provider,
            kind: kind,
            title: strings.errorTitle(for: kind, provider: provider),
            summary: strings.errorSummary(
                for: kind,
                provider: provider,
                timeoutSeconds: timeoutSeconds,
                exitCode: exitCode
            ),
            suggestedCommand: suggestedCommand,
            technicalDetail: detail,
            isWarningTone: kind == .authenticationRequired || kind == .timedOut
        )
    }

    func dismissError() {
        fetchErrors[selectedProvider] = nil
    }

    func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func openTerminalApp() {
        let terminalURL = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        let targetURL = FileManager.default.fileExists(atPath: terminalURL.path)
            ? terminalURL
            : NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        guard let targetURL else { return }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: targetURL, configuration: config)
    }

    var hotKeyError: String? {
        guard let hotKeyRegistrationError else { return nil }
        return strings.hotKeyRegistrationFailed(
            spec: hotKeyRegistrationError.spec,
            status: hotKeyRegistrationError.status
        )
    }

    var statusNotice: String? {
        guard let kind = noticeKinds[selectedProvider] else { return nil }
        switch kind {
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

    var menuBarPresentation: MenuBarPresentation {
        MenuBarFormatter.build(
            provider: selectedProvider,
            snapshot: snapshot,
            isLoading: isLoading,
            loadingLabel: strings.loadingShort,
            customization: menuBarCustomization
        )
    }

    var menuBarTooltip: String {
        if let snapshot {
            let age = UsageParser.formatRelativeAge(since: snapshot.fetchedAt, now: now, language: language)
            return strings.menuBarTooltip(provider: selectedProvider, age: age, hotKey: hotKey.displayString)
        }
        return strings.menuBarTooltipEmpty(provider: selectedProvider, hotKey: hotKey.displayString)
    }

    func selectProvider(_ provider: UsageProvider) {
        guard selectedProvider != provider else { return }
        selectedProvider = provider
        now = Date()
    }

    func tickNow() {
        now = Date()
        for provider in UsageProvider.allCases {
            if let snap = snapshots[provider],
               !loadingProviders.contains(provider),
               now.timeIntervalSince(snap.fetchedAt) >= policy.shortcutCooldown,
               case .cooldownCache = noticeKinds[provider]
            {
                noticeKinds[provider] = nil
            }
        }
    }

    func handleTrigger(_ trigger: RefreshTrigger) {
        now = Date()
        let provider = selectedProvider
        let decision = policy.decide(
            trigger: trigger,
            isInFlight: loadingProviders.contains(provider),
            lastFetchedAt: snapshots[provider]?.fetchedAt,
            now: now
        )

        switch decision {
        case .cacheOnly:
            if let snap = snapshots[provider],
               now.timeIntervalSince(snap.fetchedAt) >= policy.shortcutCooldown,
               case .cooldownCache = noticeKinds[provider]
            {
                noticeKinds[provider] = nil
            }
        case .alreadyInFlight:
            noticeKinds[provider] = .alreadyInFlight
        case .useCache(let remainingCooldown):
            let seconds = max(1, Int(ceil(remainingCooldown)))
            noticeKinds[provider] = .cooldownCache(seconds: seconds)
        case .fetch:
            startFetch(for: provider)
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
        let provider = selectedProvider
        do {
            try launchAgentManager.setEnabled(enabled)
            launchAtLogin = launchAgentManager.isEnabled()
            noticeKinds[provider] = enabled ? .launchAtLoginEnabled : .launchAtLoginDisabled
        } catch let error as LaunchAgentError {
            launchAtLogin = launchAgentManager.isEnabled()
            switch error {
            case .executableMissing(let path):
                noticeKinds[provider] = .launchAtLoginExecutableMissing(path)
            case .launchctlFailed(let code, let stderr):
                noticeKinds[provider] = .launchAtLoginLaunchctlFailed(code: code, stderr: stderr)
            }
        } catch {
            launchAtLogin = launchAgentManager.isEnabled()
            noticeKinds[provider] = .launchAtLoginFailed(error.localizedDescription)
        }
    }

    private func startFetch(for provider: UsageProvider) {
        guard activeTasks[provider] == nil else { return }

        loadingProviders.insert(provider)
        fetchErrors[provider] = nil
        noticeKinds[provider] = nil

        let cacheStore = cacheStores[provider] ?? QuotaCacheStore(provider: provider)
        activeTasks[provider] = Task { [agyRunner, codexRunner] in
            defer {
                self.loadingProviders.remove(provider)
                self.activeTasks[provider] = nil
                self.now = Date()
            }

            do {
                let fresh: QuotaSnapshot
                switch provider {
                case .antigravity:
                    fresh = try await agyRunner.fetchUsage(timeout: 30)
                case .codex:
                    fresh = try await codexRunner.fetchUsage(timeout: 20)
                }
                self.snapshots[provider] = fresh
                self.fetchErrors[provider] = nil
                self.noticeKinds[provider] = nil
                do {
                    try cacheStore.save(fresh)
                } catch {
                    self.noticeKinds[provider] = .cacheSaveFailed(error.localizedDescription)
                }
            } catch {
                self.fetchErrors[provider] = error
            }
        }
    }
}
