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

    var loadingTitle: String {
        isKorean ? "agy /usage 조회 중..." : "Checking agy /usage..."
    }

    var loadingSubtitle: String {
        isKorean ? "공식 CLI 응답을 기다리고 있습니다 (약 5~8초)" : "Waiting for official CLI response (~5–8s)"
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

    var showMenuBarSummaryLabel: String {
        isKorean ? "메뉴바 잔여율 표시" : "Show summary in menu bar"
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

    var footerRefreshing: String {
        isKorean ? "agy /usage 조회 중..." : "Checking agy /usage..."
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

    func menuBarTooltip(age: String, hotKey: String) -> String {
        "Antigravity Usage · \(age) (\(hotKey))"
    }

    func menuBarTooltipEmpty(hotKey: String) -> String {
        isKorean
            ? "Antigravity Usage · 단축키 \(hotKey)"
            : "Antigravity Usage · Shortcut \(hotKey)"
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

    func emptyDescription(hotKey: String) -> String {
        isKorean
            ? "정책 준수를 위해 백그라운드 폴링 없이 단축키(\(hotKey))나 새로고침을 누를 때만 1회 호출합니다."
            : "No background polling. Runs once only when you press \(hotKey) or Refresh."
    }

    func footerAgeManualOnly(age: String) -> String {
        isKorean ? "\(age) · 수동 전용" : "\(age) · Manual only"
    }

    func accessibilityBannerText(hotKey: String) -> String {
        isKorean
            ? "최상위 단축키(\(hotKey)) 적용을 위해 손쉬운 사용 권한이 필요합니다"
            : "Grant Accessibility access for top-priority \(hotKey) shortcut"
    }
}
