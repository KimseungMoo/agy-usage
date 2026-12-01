import AgyUsageCore
import Foundation

struct AppStrings: Sendable {
    let language: AppLanguage

    private var isKorean: Bool { language == .korean }

    var loadingShort: String {
        isKorean ? "조회중" : "Loading"
    }

    var alreadyInFlightNotice: String {
        isKorean ? "이미 사용량을 조회 중입니다" : "Already checking usage"
    }

    var launchAtLoginEnabledNotice: String {
        isKorean ? "로그인 시 자동 실행을 켰습니다" : "Launch at login enabled"
    }

    var launchAtLoginDisabledNotice: String {
        isKorean ? "로그인 시 자동 실행을 껐습니다" : "Launch at login disabled"
    }

    var settingsHelp: String {
        isKorean ? "설정" : "Settings"
    }

    var emptyTitle: String {
        isKorean ? "아직 사용량을 조회하지 않았습니다" : "No usage fetched yet"
    }

    var checkUsageNow: String {
        isKorean ? "지금 사용량 확인" : "Check Usage Now"
    }

    var fetchFailedTitle: String {
        isKorean ? "조회 실패" : "Check Failed"
    }

    var retryButton: String {
        isKorean ? "다시 시도" : "Try Again"
    }

    var cachedFallbackBadge: String {
        isKorean ? "이전 캐시 표시 중" : "Showing cached data"
    }

    var openTerminalButton: String {
        isKorean ? "터미널 열기" : "Open Terminal"
    }

    var openTerminalShort: String {
        isKorean ? "터미널" : "Terminal"
    }

    var copyCommandButton: String {
        isKorean ? "복사" : "Copy"
    }

    var copiedBadge: String {
        isKorean ? "복사됨" : "Copied"
    }

    var showDetailsLabel: String {
        isKorean ? "상세 로그" : "Details"
    }

    var hideDetailsLabel: String {
        isKorean ? "접기" : "Hide"
    }

    var dismissErrorHelp: String {
        isKorean ? "오류 닫기" : "Dismiss error"
    }

    var shortcutLabel: String {
        isKorean ? "단축키" : "Shortcut"
    }

    var topPriorityActive: String {
        isKorean ? "최상위 우선순위 활성" : "Top-priority hook active"
    }

    var fallbackModePermissionNeeded: String {
        isKorean ? "기본 모드 · 손쉬운 사용 권한 필요" : "Fallback mode · Accessibility needed"
    }

    var openPermissionButton: String {
        isKorean ? "권한 열기" : "Open Settings"
    }

    var launchAtLoginLabel: String {
        isKorean ? "로그인 시 자동 실행" : "Launch at login"
    }

    var languageLabel: String {
        isKorean ? "언어" : "Language"
    }

    var quitAppLabel: String {
        isKorean ? "앱 종료" : "Quit"
    }

    var generalTab: String {
        isKorean ? "일반" : "General"
    }

    var menuBarTab: String {
        isKorean ? "메뉴바" : "Menu Bar"
    }

    var displayModeLabel: String {
        isKorean ? "표시 방식" : "Display mode"
    }

    var metricsLabel: String {
        isKorean ? "표시 항목" : "Metrics"
    }

    var showPercentSignLabel: String {
        isKorean ? "% 기호 표시" : "Show % sign"
    }

    var baseColorLabel: String {
        isKorean ? "기본 색상" : "Base color"
    }

    var warningHighlightLabel: String {
        isKorean ? "경고 색상 강조" : "Warning highlight"
    }

    var warningHighlightCaption: String {
        isKorean ? "≤50% 주황 · ≤20% 빨강 (기본 색상보다 우선)" : "≤50% amber · ≤20% red (overrides base color)"
    }

    var geminiMetricChip: String {
        "G · Gemini"
    }

    var claudeMetricChip: String {
        "C · Claude"
    }

    var fiveHourMetricChip: String {
        isKorean ? "5h · 5시간" : "5h · 5-Hour"
    }

    var weeklyMetricChip: String {
        isKorean ? "w · 주간" : "w · Weekly"
    }

    var footerManualOnly: String {
        isKorean ? "수동 조회 전용" : "Manual check only"
    }

    var footerRefreshHint: String {
        isKorean ? "⌘ R 갱신" : "⌘ R Refresh"
    }

    var permissionSettingsButton: String {
        isKorean ? "권한 설정" : "Allow"
    }

    var recordShortcutPrompt: String {
        isKorean ? "키 조합 입력..." : "Press keys..."
    }

    var recordShortcutHelp: String {
        isKorean ? "클릭 후 원하는 단축키를 누르세요 (Esc 취소)" : "Click and press shortcut (Esc to cancel)"
    }

    var resetShortcutHelp: String {
        isKorean ? "기본 단축키(⌃ ⌥ U)로 복원" : "Reset to default (⌃ ⌥ U)"
    }

    var modifierRequiredHint: String {
        isKorean ? "⌃ ⌥ ⌘ 포함 필요" : "Include ⌃ ⌥ ⌘"
    }

    var contextMenuOpen: String {
        isKorean ? "팝오버 열기" : "Open Popover"
    }

    var contextMenuRefresh: String {
        isKorean ? "새로고침" : "Refresh"
    }

    var contextMenuQuit: String {
        isKorean ? "종료" : "Quit"
    }

    func modeLabel(_ mode: MenuBarDisplayMode) -> String {
        switch mode {
        case .items: return isKorean ? "항목" : "Items"
        case .lowest: return isKorean ? "최저" : "Min"
        case .iconOnly: return isKorean ? "아이콘" : "Icon"
        }
    }

    func baseColorPresetLabel(_ preset: MenuBarBaseColorPreset) -> String {
        switch preset {
        case .system: return isKorean ? "기본" : "Default"
        case .highContrast: return isKorean ? "고대비" : "Contrast"
        case .emerald: return isKorean ? "에메랄드" : "Emerald"
        case .cyan: return isKorean ? "시안" : "Cyan"
        }
    }

    func loadingTitle(for provider: UsageProvider) -> String {
        isKorean ? "\(provider.cliCommandLabel) 조회 중..." : "Checking \(provider.cliCommandLabel)..."
    }

    func loadingSubtitle(for provider: UsageProvider) -> String {
        switch provider {
        case .antigravity:
            return isKorean ? "공식 CLI 응답을 기다리고 있습니다 (약 5~8초)" : "Waiting for official CLI response (~5–8s)"
        case .codex:
            return isKorean ? "Codex 앱 서버에서 사용량을 읽고 있습니다 (약 1~2초)" : "Reading rate limits from Codex app-server (~1–2s)"
        }
    }

    func footerRefreshing(for provider: UsageProvider) -> String {
        isKorean ? "\(provider.cliCommandLabel) 조회 중..." : "Checking \(provider.cliCommandLabel)..."
    }

    func menuBarTooltip(provider: UsageProvider, age: String, hotKey: String) -> String {
        "\(provider.headerTitle) · \(age) (\(hotKey))"
    }

    func menuBarTooltipEmpty(provider: UsageProvider, hotKey: String) -> String {
        isKorean
            ? "\(provider.headerTitle) · 단축키 \(hotKey)"
            : "\(provider.headerTitle) · Shortcut \(hotKey)"
    }

    func cooldownCacheNotice(seconds: Int) -> String {
        isKorean
            ? "방금 조회한 캐시 표시 중 (\(seconds)초 후 갱신)"
            : "Showing cached data (refresh in \(seconds)s)"
    }

    func launchAtLoginFailedNotice(detail: String) -> String {
        isKorean
            ? "자동 실행 설정 실패: \(detail)"
            : "Launch at login failed: \(detail)"
    }

    func cacheSaveFailedNotice(detail: String) -> String {
        isKorean
            ? "캐시 저장 실패: \(detail)"
            : "Failed to save cache: \(detail)"
    }

    func hotKeyRegistrationFailed(spec: HotKeySpec, status: OSStatus) -> String {
        isKorean
            ? "단축키 \(spec.displayString) 등록 실패 (다른 앱과 충돌 가능, 코드 \(status))"
            : "Shortcut \(spec.displayString) failed to register (possible conflict, code \(status))"
    }

    func refreshHelp(canRefresh: Bool) -> String {
        if isKorean {
            return canRefresh ? "사용량 새로고침 (⌘ R)" : "잠시 후 다시 새로고침 가능 (⌘ R)"
        }
        return canRefresh ? "Refresh usage (⌘ R)" : "Refresh available shortly (⌘ R)"
    }

    func emptyDescription(provider: UsageProvider, hotKey: String) -> String {
        switch provider {
        case .antigravity:
            return isKorean
                ? "정책 준수를 위해 백그라운드 폴링 없이 단축키(\(hotKey))나 새로고침을 누를 때만 1회 호출합니다."
                : "No background polling. Runs once only when you press \(hotKey) or Refresh."
        case .codex:
            return isKorean
                ? "백그라운드 폴링 없이 단축키(\(hotKey))나 새로고침을 누를 때만 공식 Codex app-server를 1회 조회합니다."
                : "No background polling. Queries Codex app-server once when you press \(hotKey) or Refresh."
        }
    }

    func footerAgeManualOnly(age: String) -> String {
        isKorean ? "\(age) · 수동 전용" : "\(age) · Manual only"
    }

    func accessibilityBannerText(hotKey: String) -> String {
        isKorean
            ? "최상위 단축키(\(hotKey)) 적용을 위해 손쉬운 사용 권한이 필요합니다"
            : "Grant Accessibility access for top-priority \(hotKey) shortcut"
    }

    func errorTitle(for kind: UsageFailureKind, provider: UsageProvider) -> String {
        switch kind {
        case .authenticationRequired:
            return isKorean ? "로그인이 필요합니다" : "Sign-in Required"
        case .cliNotFound:
            return isKorean ? "\(provider.cliCommandLabel) CLI를 찾을 수 없습니다" : "\(provider.cliCommandLabel) CLI Not Found"
        case .timedOut:
            return isKorean ? "응답 시간 초과" : "Request Timed Out"
        case .unrecognizedOutput:
            return isKorean ? "사용량 형식을 읽지 못했습니다" : "Unrecognized Output"
        case .commandFailed:
            return isKorean ? "사용량 조회 실패" : "Usage Check Failed"
        }
    }

    func errorSummary(
        for kind: UsageFailureKind,
        provider: UsageProvider,
        timeoutSeconds: Int?,
        exitCode: Int32?
    ) -> String {
        switch kind {
        case .authenticationRequired:
            switch provider {
            case .antigravity:
                return isKorean
                    ? "터미널에서 agy를 실행해 로그인한 뒤 다시 시도하세요."
                    : "Run agy in Terminal to sign in, then try again."
            case .codex:
                return isKorean
                    ? "터미널에서 codex login으로 로그인한 뒤 다시 시도하세요."
                    : "Run codex login in Terminal to sign in, then try again."
            }
        case .cliNotFound:
            switch provider {
            case .antigravity:
                return isKorean
                    ? "Antigravity CLI(agy) 설치 여부와 PATH 경로를 확인하세요."
                    : "Verify agy is installed and available on your PATH."
            case .codex:
                return isKorean
                    ? "Codex CLI(codex) 설치 여부와 PATH 경로를 확인하세요."
                    : "Verify codex is installed and available on your PATH."
            }
        case .timedOut:
            let seconds = timeoutSeconds ?? 30
            return isKorean
                ? "\(seconds)초 내에 응답이 없었습니다. 네트워크 상태나 CLI 로그인 대기 여부를 확인하세요."
                : "No response within \(seconds)s. Check your connection or CLI sign-in status."
        case .unrecognizedOutput:
            return isKorean
                ? "CLI 응답에서 사용량 정보를 찾지 못했습니다. 상세 로그를 확인하세요."
                : "Could not parse quota data from CLI output. Inspect details below."
        case .commandFailed:
            if let exitCode {
                return isKorean
                    ? "\(provider.cliCommandLabel) 실행 중 오류가 발생했습니다 (종료 코드 \(exitCode))."
                    : "\(provider.cliCommandLabel) exited with an error (code \(exitCode))."
            }
            return isKorean
                ? "\(provider.cliCommandLabel) 사용량을 가져오지 못했습니다. 상세 로그를 확인하세요."
                : "Failed to read usage from \(provider.cliCommandLabel). Inspect details below."
        }
    }
}
