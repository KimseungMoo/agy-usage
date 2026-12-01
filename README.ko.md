<div align="center">

<img src="Resources/AppIcon.png" width="88" alt="AgyUsage 아이콘" />

# AgyUsage

Antigravity CLI(`agy`)의 모델 잔여 사용량을 필요할 때만 깔끔하게 확인하는 경량 macOS 메뉴바 앱입니다.

[English](README.md) | 한국어

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-18181B?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square)
![License MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)

</div>

---

<p align="center">
  <img src="docs/screenshot-ko.png" width="300" alt="AgyUsage 팝오버 (한국어)" />
  <img src="docs/screenshot-en.png" width="300" alt="AgyUsage 팝오버 (영어)" />
</p>

## 주요 기능

- **메뉴바 상시 노출**: 마지막 조회 기준 5시간 잔여율을 메뉴바에 간결하게 표시합니다(예: `G88 C86`). 설정에서 숫자 없이 아이콘만 표시할 수도 있습니다.
- **최상위 글로벌 단축키 팝오버**: 어디서든 `⌃ ⌥ U`를 누르면 팝오버가 열립니다. 손쉬운 사용 권한이 허용되어 있으면 세션 최상위 `CGEventTap`으로 다른 단축키 앱보다 먼저 키 입력을 처리하며, 권한 허용 전에는 Carbon 글로벌 단축키로 동작합니다.
- **정책 준수 수동 호출**: 백그라운드 자동 폴링이나 앱 시작 시 자동 호출을 하지 않고, 사용자가 직접 요청할 때만 공식 `agy -p "/usage"` 명령을 실행합니다.
- **macOS 네이티브 다크/라이트 UI**: 시스템 화면 모드에 맞춰 고정폭 퍼센트, 5시간/주간 진행 바, 리셋 카운트다운을 보여주며, 설정 전환 시 창 크기 변화나 깜빡임 없이 제자리에서 전환됩니다.
- **한국어/영어 실시간 전환**: 첫 실행 시 macOS 기본 언어를 자동 감지하며, 설정에서 `한국어`와 `English`를 재시작 없이 바로 바꿀 수 있습니다.
- **재부팅 시 자동 실행**: 사용자 `LaunchAgent`(`~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`)로 로그인 시 자동 실행되며, 팝오버 설정에서도 켜고 끌 수 있습니다.

## 정책 준수 및 과다 호출 방지

AgyUsage는 백엔드 과부하나 정책 위반 위험을 막기 위해 비공식 내부 API나 인증 토큰 파일을 건드리지 않고, 공식 `agy -p "/usage" --print-timeout 25s` CLI만 아래 조건에서 호출합니다.

| 트리거 | `agy` 호출 여부 | 동작 방식 |
| --- | --- | --- |
| 앱 시작 | 호출 안 함 | 디스크에 저장된 마지막 캐시만 로드 |
| 메뉴바 아이콘 좌클릭 | 호출 안 함 | 캐시된 데이터로 팝오버를 즉시 열거나 닫음 |
| 글로벌 단축키 (`⌃ ⌥ U`) | 조건부 호출 | 마지막 조회로부터 60초 이상 지났을 때만 1회 호출, 이내면 캐시 표시 |
| 새로고침 버튼 / `⌘ R` | 조건부 호출 | 마지막 조회로부터 15초 이상 지났을 때만 1회 호출 |
| 조회 진행 중 재호출 | 호출 안 함 | 중복 실행을 막고 기존 요청 완료를 대기 |

팝오버가 열려 있는 동안 동작하는 5초 간격 타이머는 상대 시각 라벨("2분 전 확인")과 쿨다운 표시만 갱신하며 `agy`를 호출하지 않습니다.

## 단축키 및 조작법

| 동작 | 입력 |
| --- | --- |
| 팝오버 토글 및 조건부 갱신 (60초 쿨다운) | `⌃ ⌥ U` (설정에서 변경 가능) |
| 팝오버 내 수동 새로고침 (15초 쿨다운) | `⌘ R` 또는 새로고침 버튼 |
| 캐시 결과만 즉시 열기/닫기 | 메뉴바 아이콘 좌클릭 |
| 컨텍스트 메뉴 (열기, 새로고침, 종료) | 메뉴바 아이콘 우클릭 |
| 팝오버 닫기 | `Esc` 또는 바깥 영역 클릭 |
| 앱 종료 | `⌘ Q` 또는 설정 → 앱 종료 |

## 사전 요구사항

- **macOS 14.0 (Sonoma)** 이상
- **Swift 6 / Xcode** (또는 Swift 6.0을 지원하는 Xcode Command Line Tools)
- **Antigravity CLI (`agy`)** 설치 및 로그인 완료 (`agy -p "/usage"`가 터미널에서 정상 동작하는 상태)

## 설치 및 실행

```bash
git clone https://github.com/KimseungMoo/agy-usage.git
cd agy-usage
swift test
bash scripts/build-app.sh --install --enable-autostart
```

`scripts/build-app.sh --install --enable-autostart`는 다음 작업을 순서대로 수행합니다.
1. 릴리즈 바이너리를 빌드합니다(`swift build -c release`).
2. `Resources/Info.plist`와 `Resources/AppIcon.icns`를 묶어 `AgyUsage.app` 번들을 만들고 ad-hoc 서명합니다.
3. `/Applications/AgyUsage.app`에 설치하고 LaunchServices 및 Spotlight 색인을 갱신합니다.
4. `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`를 등록·실행해 재부팅 시에도 자동 실행되도록 설정합니다.

추가 실행 옵션:
- 설치 없이 스테이징 번들(`dist/AgyUsage.app`)만 빌드: `bash scripts/build-app.sh`
- 자동 실행 등록 없이 설치만 진행: `bash scripts/build-app.sh --install`
- 설치된 바이너리로 1회 CLI 검증:
  ```bash
  /Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-once
  ```

## 권한 및 개인정보 보호

- **손쉬운 사용(Accessibility) 권한**: 선택 사항입니다. 다른 글로벌 단축키 앱(예: Raycast)보다 먼저 `⌃ ⌥ U`를 가로채는 `CGEventTap` 최상위 모드를 쓰려면 **시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용**에서 `AgyUsage`를 허용해 주세요. 허용하지 않아도 Carbon 단축키(`GetEventDispatcherTarget()`) 모드로 동작하며, 앱은 등록된 단축키 외 어떤 키 입력도 기록하거나 외부로 전송하지 않습니다.
- **로컬 저장소**: 마지막 조회 스냅샷만 `~/Library/Application Support/AgyUsage/last-usage.json`에 저장되며, 앱 자체가 외부 네트워크 통신이나 텔레메트리를 수행하지 않습니다.

## 프로젝트 구조

```text
agy-usage/
├── Package.swift
├── docs/
│   ├── screenshot-en.png
│   └── screenshot-ko.png
├── Resources/
│   ├── AppIcon.icns
│   ├── AppIcon.png
│   └── Info.plist
├── Sources/
│   ├── AgyUsageCore/
│   │   ├── AgyRunner.swift       # `agy -p "/usage"` 경로 탐색 및 실행
│   │   ├── AppLanguage.swift     # 한국어/영어 설정 및 시스템 언어 기본값
│   │   ├── QuotaModels.swift     # 그룹, 윈도우, 메뉴바 요약 모델
│   │   ├── UsageParser.swift     # ANSI·스피너 정리 및 TTY/탭 ISO 파서
│   │   └── UsagePolicy.swift     # 쿨다운 정책 및 원자적 JSON 캐시
│   └── AgyUsageApp/
│       ├── AppDelegate.swift     # 메뉴바 아이템, 팝오버 수명주기, 키 모니터
│       ├── AppStrings.swift      # 한국어/영어 UI 문구 테이블
│       ├── HotKeyManager.swift   # 세션 최상위 CGEventTap 및 Carbon fallback
│       ├── LaunchAgentManager.swift
│       ├── OrcaTheme.swift       # 다크/라이트 적응형 색상 팔레트
│       ├── ShortcutRecorderView.swift
│       ├── UsagePopoverView.swift
│       ├── UsageStore.swift
│       └── main.swift            # GUI 진입점 및 `--check-once` 모드
├── Tests/
│   └── AgyUsageCoreTests/
│       └── UsageCoreTests.swift
└── scripts/
    ├── build-app.sh
    └── generate-icon.swift
```

## 제거 방법

```bash
launchctl bootout "gui/$(id -u)/io.github.kimseungmoo.agy-usage" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist
rm -rf /Applications/AgyUsage.app
rm -rf ~/Library/Application\ Support/AgyUsage
defaults delete io.github.kimseungmoo.agy-usage 2>/dev/null || true
```

## 트러블슈팅

- **`swift test` 또는 `swift build` 시 `SDK` 경로 오류가 나는 경우**:
  Command Line Tools의 `SDK` 경로가 비어 있고 Xcode가 설치되어 있다면 `SDKROOT`를 명시해 실행하세요.
  ```bash
  export SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  ```
- **`agy CLI를 찾을 수 없습니다` 오류가 표시되는 경우**:
  `AgyRunner`는 `~/.local/bin/agy`, `~/.gemini/antigravity-cli/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, `PATH` 순으로 탐색합니다. 터미널에서 `which agy`가 실행 파일을 가리키는지 확인하세요.
- **재빌드 후 최상위 단축키 우선순위가 풀린 경우**:
  ad-hoc 서명 앱은 바이너리가 바뀌면 macOS가 새 앱으로 인식할 수 있습니다. **시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용**에서 `AgyUsage`를 한 번 껐다 켜면 앱 재시작 없이 2초 내에 최상위 모드로 복귀합니다.

## 라이선스 및 고지

이 프로젝트는 [MIT License](LICENSE)를 따릅니다.

> **안내**: AgyUsage는 개인이 제작한 비공식 오픈소스 유틸리티이며 Google 또는 Antigravity의 공식 제품이 아닙니다.
