# AgyUsage macOS 메뉴바 앱 구현 기록

- 날짜: 2026-12-01
- 유형: feat
- 대상 경로: `~/Documents/GitHub/agy-usage` (설치: `~/Applications/AgyUsage.app`)

## 변경 요약

1. **코어 패키지 (`Sources/AgyUsageCore`)**
   - `QuotaModels.swift`: 그룹(`Gemini Models`, `Claude and GPT models`), 윈도우 유형(`fiveHour`, `weekly`, `other`), 메뉴바 요약(`G88 C86` 형식) 모델 정의
   - `UsageParser.swift`: ANSI 제어 문자 및 `\r` 스피너 정리, TTY 공백 구분과 비대화형 탭 구분 ISO-8601 타임스탬프(`YYYY-MM-DDTHH:MM:SSZ`) 모두 파싱, 리셋 시각 및 상대 카운트다운 포맷 지원
   - `UsagePolicy.swift`: 트리거별 정책(`menuClick`은 캐시 전용, `shortcut`은 60초 쿨다운, `manual`은 15초 쿨다운, 진행 중 중복 호출 차단)과 원자적 JSON 캐시(`~/Library/Application Support/AgyUsage/last-usage.json`) 구현
   - `AgyRunner.swift`: `~/.local/bin/agy` 경로 명시 탐색, `agy -p "/usage" --print-timeout 25s` 실행, stdout/stderr 동시 drain 및 30초 타임아웃/취소 처리
2. **메뉴바 앱, 아이콘, 자동 실행 (`Sources/AgyUsageApp`, `Resources`, `scripts`)**
   - `HotKeyManager.swift`: Carbon `RegisterEventHotKey` 기반 글로벌 단축키(기본 `⌃⌥U`, 사용자 변경 및 충돌 메시지 지원)
   - `LaunchAgentManager.swift`: `~/Library/LaunchAgents/com.sunmoo.agy-usage.plist` 기반 로그인 시 자동 실행 관리(`RunAtLoad = true`, 앱 내 해제 시 실행 중인 앱 종료 방지를 위해 `bootout` 대신 plist 제거 및 `launchctl disable` 적용)
   - `UsageStore.swift`: 앱 시작 시 자동 호출 없이 디스크 캐시만 로드, 단축키/수동 새로고침 정책 적용, `LaunchAgentManager` 연동
   - `OrcaTheme.swift`, `UsagePopoverView.swift`, `ShortcutRecorderView.swift`: macOS 다크/라이트 적응형 중립 팔레트, 1px 보더 카드, 5pt 프로그레스 바, 고정폭 수치 및 설정 드로어 구현
   - `AppDelegate.swift`, `main.swift`: `LSUIElement` 메뉴바 앱, 이중 원호 게이지 18×18 템플릿 아이콘, 좌클릭 캐시 팝오버, 우클릭 메뉴, `NSPopover` 동적 높이 보정(`.preferredContentSize` + `.maxY` + `.fixedSize`), `--check-once` 플래그(`Task.detached`) 구현
   - `scripts/generate-icon.swift`, `Resources/AppIcon.icns`, `Resources/AppIcon.png`: Orca 다크 스퀘어클 및 에메랄드/블루 이중 원호 게이지 앱 아이콘 생성 및 번들 등록
   - `scripts/build-app.sh`: 릴리즈 빌드, 서명, `~/Applications` 설치, `--enable-autostart` 시 `LaunchAgent` 등록 및 즉시 bootstrap 지원

## 핵심 판단 및 기각한 대안

- **네이티브 Swift + AppKit/SwiftUI + Carbon 채택 (Electron/Tauri, CGEventTap 기각)**: 상시 메뉴바 유틸리티의 메모리 오버헤드를 줄이고, 손쉬운 사용 권한 없이 글로벌 단축키를 등록하기 위해 Carbon `RegisterEventHotKey`와 네이티브 앱 구성을 선택했다.
- **사용자 LaunchAgent 채택 (`SMAppService.mainApp` 단독 사용 기각)**: ad-hoc 서명 앱에서 재부팅 후 로그인 항목이 풀리는 문제를 피하기 위해 `~/Library/LaunchAgents/com.sunmoo.agy-usage.plist`와 `launchctl` 기반으로 전환했다.
- **공식 CLI 온디맨드 호출 전용 (백그라운드 폴링, 내부 API/파일 우회 기각)**: 정책 준수를 위해 백그라운드 폴링과 시작 시 자동 호출을 두지 않고 `agy -p "/usage"`만 필요 시 호출하도록 제한했다. 팝오버가 열려 있는 동안 동작하는 5초 타이머는 UI의 상대 시간 라벨만 갱신한다.
- **실행 중 발견 및 수정 사항**:
  - 최상위 `main.swift`의 `--check-once` 모드에서 일반 `Task`가 `@MainActor`를 상속해 `DispatchSemaphore.wait()`와 데드락을 일으킨 문제를 `Task.detached`로 해결했다.
  - 비대화형 파이프로 `agy -p "/usage"`를 실행할 때 탭 구분자와 ISO-8601 UTC 타임스탬프가 출력되는 것을 확인하고 파서에 반영했다.
  - `NSHostingController.sizingOptions = .intrinsicContentSize` 사용 시 `preferredContentSize`가 `(0, 0)`으로 남아 팝오버가 정사각형으로 잘리던 문제를 `.preferredContentSize`, `preferredEdge: .maxY`, `.fixedSize(horizontal: false, vertical: true)`로 수정했다.

## 검증 근거

- 단위 테스트: `SDKROOT=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk swift test` 실행 결과 7개 테스트 전부 통과(0.072초)
- 빌드·서명·설치: `bash ~/Documents/GitHub/agy-usage/scripts/build-app.sh --install --enable-autostart` 완료 후 `codesign --verify --deep --strict ~/Applications/AgyUsage.app` 통과
- 아이콘 확인: `AppIcon.png` 시각 점검 및 번들 내 `AppIcon.icns`(998KB)와 `Info.plist`의 `CFBundleIconFile = AppIcon` 확인
- 자동 실행 확인: `plutil -lint ~/Library/LaunchAgents/com.sunmoo.agy-usage.plist` 통과 및 `launchctl print gui/501/com.sunmoo.agy-usage`에서 `state = running`, `pid = 22790` 확인
- GitHub 저장소: `KimseungMoo/agy-usage` private 저장소 생성 및 `main` 브랜치 푸시 확인
