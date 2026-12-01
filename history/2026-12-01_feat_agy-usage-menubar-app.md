# AgyUsage macOS 메뉴바 앱 구현 기록

- 날짜: 2026-12-01
- 유형: feat
- 대상 경로: `~/Documents/GitHub/agy-usage` (설치: `/Applications/AgyUsage.app`)

## 변경 요약

1. **코어 패키지 (`Sources/AgyUsageCore`)**
   - `QuotaModels.swift`: 그룹(`Gemini Models`, `Claude and GPT models`), 윈도우 유형(`fiveHour`, `weekly`, `other`), 메뉴바 요약(`G88 C86` 형식) 모델 정의
   - `UsageParser.swift`: ANSI 제어 문자 및 `\r` 스피너 정리, TTY 공백 구분과 비대화형 탭 구분 ISO-8601 타임스탬프(`YYYY-MM-DDTHH:MM:SSZ`) 모두 파싱, 리셋 시각 및 상대 카운트다운 포맷 지원
   - `UsagePolicy.swift`: 트리거별 정책(`menuClick`은 캐시 전용, `shortcut`은 60초 쿨다운, `manual`은 15초 쿨다운, 진행 중 중복 호출 차단)과 원자적 JSON 캐시(`~/Library/Application Support/AgyUsage/last-usage.json`) 구현
   - `AgyRunner.swift`: `~/.local/bin/agy` 경로 명시 탐색, `agy -p "/usage" --print-timeout 25s` 실행, stdout/stderr 동시 drain 및 30초 타임아웃/취소 처리
2. **메뉴바 앱, 최상위 단축키, 아이콘, 자동 실행 (`Sources/AgyUsageApp`, `Resources`, `scripts`)**
   - `HotKeyManager.swift`: 손쉬운 사용 권한이 있으면 `.cgSessionEventTap` + `.headInsertEventTap`으로 최상위 단축키를 가로채고(`keyDown`/`keyUp` 소비), 권한 전에는 `GetEventDispatcherTarget()` 기반 Carbon 단축키로 fallback하며 2초 간격 권한 확인 타이머로 자동 승격 지원
   - `LaunchAgentManager.swift`: `~/Library/LaunchAgents/com.sunmoo.agy-usage.plist` 기반 로그인 시 자동 실행 관리(`RunAtLoad = true`, 앱 내 해제 시 실행 중인 앱 종료 방지를 위해 `bootout` 대신 plist 제거 및 `launchctl disable` 적용)
   - `UsageStore.swift`: 앱 시작 시 자동 호출 없이 디스크 캐시만 로드, 단축키/수동 새로고침 정책 적용, 단축키 우선순위 모드 및 손쉬운 사용 권한 안내 연동
   - `OrcaTheme.swift`, `UsagePopoverView.swift`, `ShortcutRecorderView.swift`: macOS 다크/라이트 적응형 중립 팔레트, 1px 보더 카드, 5pt 프로그레스 바, 고정폭 수치, 권한 안내 배너 및 깜빡임 없는 `ZStack` 인플레이스 설정 전환(일시 상태 알림은 푸터에 배치) 구현
   - `AppDelegate.swift`, `main.swift`: `LSUIElement` 메뉴바 앱, 이중 원호 게이지 18×18 템플릿 아이콘, 좌클릭 캐시 팝오버, 우클릭 메뉴, `NSPopover` 동적 높이 보정(`.preferredContentSize` + `.maxY` + `.fixedSize`), `--check-once` 플래그(`Task.detached`) 구현
   - `scripts/generate-icon.swift`, `Resources/AppIcon.icns`, `Resources/AppIcon.png`, `Resources/Info.plist`: Orca 다크 스퀘어클 및 에메랄드/블루 이중 원호 게이지 앱 아이콘 생성, `CFBundleIconFile = AppIcon.icns` 및 버전 `0.1.1 (2)` 반영
   - `scripts/build-app.sh`: 릴리즈 빌드, 서명, `/Applications/AgyUsage.app` 설치(기존 `~/Applications/AgyUsage.app` 및 스테이징 번들 정리), `lsregister -f -R` 및 `mdimport`로 Spotlight 색인 갱신, `--enable-autostart` 시 `LaunchAgent` 등록 및 즉시 bootstrap 지원

## 핵심 판단 및 기각한 대안

- **네이티브 Swift + AppKit/SwiftUI 채택 (Electron/Tauri 기각)**: 상시 메뉴바 유틸리티의 메모리 오버헤드를 줄이고 네이티브 메뉴바·팝오버 동작을 안정적으로 구현하기 위해 선택했다.
- **최상위 `CGEventTap` + Carbon fallback 채택 (Carbon 단독 등록 기각)**: `Raycast` 등 접근성 기반 글로벌 단축키 앱이 실행 중인 환경에서 Carbon `RegisterEventHotKey`만으로는 `⌃⌥U`가 선점될 수 있어, 손쉬운 사용 권한 기반 세션 헤드 `CGEventTap`을 우선 적용하고 미허용 상태에서는 `GetEventDispatcherTarget()` Carbon fallback으로 동작하도록 구성했다.
- **`/Applications/AgyUsage.app` 설치 및 사용자 LaunchAgent 채택 (`~/Applications`, `SMAppService` 단독 사용 기각)**: Finder 응용 프로그램 폴더 노출과 Spotlight 단일 색인·아이콘 반영을 위해 `/Applications/AgyUsage.app`으로 설치 경로를 통일하고 `~/Library/LaunchAgents/com.sunmoo.agy-usage.plist`로 재부팅 자동 실행을 보장했다.
- **인플레이스 `ZStack` 크로스페이드 전환 채택 (팝오버 높이 확장 드로어 기각)**: 설정 토글 시 루트 `VStack` 높이가 바뀌며 `NSPopover` 창 리사이즈와 SwiftUI 애니메이션이 충돌해 깜빡이는 문제를 없애기 위해, 본문 높이를 유지한 채 설정 카드가 제자리에서 전환되도록 변경하고 `statusNotice` 배너는 푸터로 통합했다.
- **공식 CLI 온디맨드 호출 전용 (백그라운드 폴링, 내부 API/파일 우회 기각)**: 정책 준수를 위해 백그라운드 폴링과 시작 시 자동 호출을 두지 않고 `agy -p "/usage"`만 필요 시 호출하도록 제한했다.

## 검증 근거

- 단위 테스트: `SDKROOT=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk swift test` 실행 결과 7개 테스트 전부 통과(0.395초)
- 빌드·서명·설치: `bash ~/Documents/GitHub/agy-usage/scripts/build-app.sh --install --enable-autostart` 완료 후 `codesign --verify --deep --strict /Applications/AgyUsage.app` 통과
- 응용 프로그램·아이콘·Spotlight 확인: `/Applications/AgyUsage.app` 설치 및 `~/Applications/AgyUsage.app` 제거 확인, `NSWorkspace.shared.icon(forFile: "/Applications/AgyUsage.app")` 렌더링 이미지 확인, `mdfind 'kMDItemCFBundleIdentifier == "com.sunmoo.agy-usage"'` 결과가 `/Applications/AgyUsage.app` 단일 경로임을 확인
- 자동 실행 확인: `launchctl print gui/501/com.sunmoo.agy-usage`에서 `program = /Applications/AgyUsage.app/Contents/MacOS/AgyUsage`, `state = running`, `pid = 34217` 확인
- GitHub 저장소: `KimseungMoo/agy-usage` private 저장소 `main` 브랜치 푸시 확인
