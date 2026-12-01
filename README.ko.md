<div align="center">

<img src="Resources/AppIcon.png" width="88" alt="AgyUsage 아이콘" />

# AgyUsage

필요할 때만 Antigravity CLI(`agy`) 모델 잔여 사용량을 확인하는 macOS 메뉴바 앱입니다.

[English](README.md) | 한국어

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-18181B?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square)
![License MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)

</div>

---

AgyUsage는 마지막으로 조회한 5시간 잔여율을 macOS 메뉴바에 표시하고, 팝오버에서 5시간 및 주간 사용량과 로컬 리셋 카운트다운을 보여줍니다. 새로고침을 요청할 때만 로컬 `agy` CLI를 실행합니다.

<p align="center">
  <img src="docs/screenshot-ko.png" width="300" alt="AgyUsage 팝오버 (한국어)" />
  <img src="docs/screenshot-en.png" width="300" alt="AgyUsage 팝오버 (영어)" />
</p>

## 요구사항 및 설치

### 요구사항

- **macOS 14.0 (Sonoma)** 이상
- **Swift 6 / Xcode** (또는 Swift 6.0을 지원하는 Xcode Command Line Tools)
- **Antigravity CLI (`agy`)** 설치 및 로그인 완료 (터미널에서 `agy -p "/usage"`가 정상 동작하는 상태)

### 설치

```bash
git clone https://github.com/KimseungMoo/agy-usage.git
cd agy-usage
swift test
bash scripts/build-app.sh --install
```

설치 후 `/Applications/AgyUsage.app`을 실행합니다.

로그인 시 자동 실행되도록 사용자 `LaunchAgent`(`~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`)까지 등록하려면 `--enable-autostart` 옵션을 함께 전달합니다.

```bash
bash scripts/build-app.sh --install --enable-autostart
```

> **참고:** `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist` 파일이 이미 있으면 `bash scripts/build-app.sh --install`만 실행해도 기존 LaunchAgent 설정을 유지하고 다시 활성화합니다.

`scripts/build-app.sh`가 수행하는 작업:

1. 릴리즈 Swift 바이너리를 빌드합니다(`swift build -c release`).
2. `Resources/Info.plist`와 `Resources/AppIcon.icns`를 묶어 `AgyUsage.app` 번들을 만들고 ad-hoc 서명합니다(`codesign --force --deep --sign -`).
3. `--install` 지정 시 `/Applications/AgyUsage.app`에 설치하고 LaunchServices 및 Spotlight 메타데이터를 갱신합니다.
4. `--enable-autostart` 지정 시(또는 `--install` 실행 시 기존 LaunchAgent plist가 있을 때) `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`를 작성하고 부트스트랩합니다.

기타 실행 옵션:

- 설치 없이 스테이징 번들(`dist/AgyUsage.app`)만 빌드:
  ```bash
  bash scripts/build-app.sh
  ```
- 설치된 바이너리로 1회 CLI 조회 테스트:
  ```bash
  /Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-once
  ```

## 사용법 및 단축키

- **메뉴바 요약**: 마지막 캐시 기준 5시간 잔여율을 표시합니다(예: `G88 C86`). 설정에서 아이콘만 표시하도록 바꿀 수 있습니다.
- **팝오버**: 5시간 및 주간 잔여율 막대, 로컬 리셋 카운트다운, 제자리에서 전환되는 설정 화면을 제공하며 macOS 라이트/다크 모드에 맞춰 표시됩니다.
- **언어 전환**: 첫 실행 시 macOS 기본 언어를 자동 감지하며, 설정에서 `한국어`와 `English`를 재시작 없이 바꿀 수 있습니다.
- **로그인 시 자동 실행**: 설정 화면에서 언제든 켜고 끌 수 있습니다.

| 동작 | 입력 |
| --- | --- |
| 팝오버 토글 및 조건부 갱신 (60초 쿨다운) | `⌃ ⌥ U` (설정에서 변경 가능) |
| 팝오버 내 수동 새로고침 (15초 쿨다운) | `⌘ R` 또는 새로고침 버튼 |
| 캐시 결과만 즉시 열기/닫기 | 메뉴바 아이콘 좌클릭 |
| 컨텍스트 메뉴 (열기, 새로고침, 종료) | 메뉴바 아이콘 우클릭 |
| 팝오버 닫기 | `Esc` 또는 바깥 영역 클릭 |
| 앱 종료 | `⌘ Q` 또는 설정 → 앱 종료 |

## 갱신 동작, 권한 및 개인정보

### 수동 갱신 동작

AgyUsage는 앱 시작 시 자동 조회나 백그라운드 폴링을 하지 않습니다. 사용자가 직접 요청한 경우에만 로컬 `agy -p "/usage" --print-timeout 25s` 명령을 실행하며, 쿨다운과 중복 실행 방지를 적용합니다.

| 트리거 | `agy` 호출 여부 | 동작 방식 |
| --- | --- | --- |
| 앱 시작 | 호출 안 함 | 디스크에 저장된 마지막 캐시만 로드 |
| 메뉴바 아이콘 좌클릭 | 호출 안 함 | 캐시된 데이터로 팝오버를 즉시 열거나 닫음 |
| 글로벌 단축키 (`⌃ ⌥ U`) | 조건부 호출 | 마지막 조회로부터 60초 이상 지났을 때만 1회 호출, 이내면 캐시 표시 |
| 새로고침 버튼 / `⌘ R` | 조건부 호출 | 마지막 조회로부터 15초 이상 지났을 때만 1회 호출 |
| 조회 진행 중 재호출 | 호출 안 함 | 중복 실행을 막고 기존 요청 완료를 대기 |

팝오버가 열려 있는 동안 동작하는 5초 간격 타이머는 상대 시각과 쿨다운 표시만 갱신하며 `agy`를 호출하지 않습니다.

### 권한 및 개인정보

- **손쉬운 사용(Accessibility) 권한은 선택 사항입니다**: 권한을 허용하면 세션 최상위 `CGEventTap`으로 다른 글로벌 단축키 앱(예: Raycast)보다 먼저 단축키를 처리합니다. 허용하지 않아도 Carbon 글로벌 단축키 API(`GetEventDispatcherTarget()`)로 동작합니다. 앱은 설정된 단축키 입력만 확인하며 키 입력을 기록, 저장, 전송하지 않습니다.
- **민감 정보 미보관 및 로컬 저장**: 인증 정보나 토큰을 저장하거나 읽지 않으며, 앱 자체의 외부 네트워크 통신이나 텔레메트리가 없습니다. 모든 사용량 조회는 로컬 `agy` CLI에 위임합니다. 마지막으로 파싱한 스냅샷만 `~/Library/Application Support/AgyUsage/last-usage.json`에 저장하고, 앱 설정은 `UserDefaults`(`io.github.kimseungmoo.agy-usage`)에 보관합니다.

## 트러블슈팅

- **`swift test` 또는 `swift build` 시 `xcodebuild` / `SDKROOT` 오류가 나는 경우**:
  Xcode가 설치되어 있는데 Command Line Tools의 SDK 경로가 비어 있다면 `SDKROOT`를 직접 지정해 실행하세요.
  ```bash
  export SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  ```
- **`agy CLI를 찾을 수 없습니다` (`binaryNotFound`) 오류가 표시되는 경우**:
  `AgyRunner`는 `~/.local/bin/agy`, `~/.gemini/antigravity-cli/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, `PATH` 순으로 탐색합니다. 터미널에서 `which agy`가 실행 파일을 가리키는지 확인하세요.
- **재빌드 후 단축키 우선순위가 풀린 경우**:
  `build-app.sh`가 ad-hoc 서명(`--sign -`)을 사용하므로 바이너리가 바뀌면 macOS가 손쉬운 사용 신뢰 상태를 초기화할 수 있습니다. **시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용**에서 `AgyUsage`를 한 번 껐다 켜면 앱을 재시작하지 않아도 2초 내에 `CGEventTap` 모드로 복귀합니다.

## 제거 방법

```bash
launchctl bootout "gui/$(id -u)/io.github.kimseungmoo.agy-usage" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist
rm -rf /Applications/AgyUsage.app
rm -rf ~/Library/Application\ Support/AgyUsage
defaults delete io.github.kimseungmoo.agy-usage 2>/dev/null || true
```

## 라이선스 및 고지

이 프로젝트는 [MIT License](LICENSE)를 따릅니다.

> **안내**: AgyUsage는 개인이 제작한 비공식 오픈소스 유틸리티이며 Google 또는 Antigravity의 공식 제품이 아닙니다.
