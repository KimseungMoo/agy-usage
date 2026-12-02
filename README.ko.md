<div align="center">

<img src="Resources/AppIcon.png" width="88" alt="AgyUsage 아이콘" />

# AgyUsage

필요할 때만 Antigravity(`agy`)와 Codex(`codex`)의 잔여 사용량을 확인하는 macOS 메뉴바 앱입니다.

[English](README.md) | 한국어

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-18181B?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square)
![License MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)

</div>

---

AgyUsage는 팝오버 상단에서 `Antigravity`와 `Codex` 탭을 전환하며, 메뉴바에는 현재 선택한 에이전트의 요약만 표시합니다. 팝오버에서 5시간 및 주간 잔여율과 리셋 카운트다운을 보여주고, 사용자가 요청할 때만 로컬 CLI를 실행합니다.

<p align="center">
  <img src="docs/screenshot-ko.png" width="300" alt="AgyUsage 팝오버 (한국어)" />
</p>

## 요구사항 및 설치

### 요구사항

- **macOS 14.0 (Sonoma)** 이상 (Apple Silicon · Intel Universal 지원)
- **Antigravity CLI (`agy`)** 및/또는 **Codex CLI (`codex`)** 설치 및 로그인 완료 (터미널에서 `agy -p "/usage"` 또는 `codex`가 정상 동작하는 상태)
- *(선택, 소스 직접 빌드 시에만 필요)* **Swift 6 / Xcode** (또는 Swift 6.0을 지원하는 Xcode Command Line Tools)

### 설치

#### Homebrew

```bash
brew install --cask KimseungMoo/tap/agy-usage
```

업데이트는 다음 명령으로 진행할 수 있습니다.

```bash
brew upgrade --cask agy-usage
```

#### 직접 다운로드 (DMG)

[GitHub Releases](https://github.com/KimseungMoo/agy-usage/releases/latest)에서 `AgyUsage-macos-universal.dmg`를 내려받아 연 뒤 `AgyUsage.app`을 `Applications` 폴더로 드래그합니다.

> `AgyUsage.app`은 Apple 공증 없는 ad-hoc 서명을 사용하므로 Homebrew나 DMG로 설치한 뒤 첫 실행 시 Gatekeeper 안내가 나올 수 있습니다. **시스템 설정 → 개인정보 보호 및 보안**에서 실행을 허용하거나 아래 명령을 실행하세요.
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/AgyUsage.app
> ```

#### 설치 스크립트

```bash
curl -fsSL https://raw.githubusercontent.com/KimseungMoo/agy-usage/main/scripts/install.sh | bash
```

로그인 시 자동 실행(`LaunchAgent`: `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`)까지 함께 등록하려면 `--enable-autostart` 옵션을 전달하세요.

```bash
curl -fsSL https://raw.githubusercontent.com/KimseungMoo/agy-usage/main/scripts/install.sh | bash -s -- --enable-autostart
```

`install.sh`는 [GitHub Releases](https://github.com/KimseungMoo/agy-usage/releases/latest)에서 `AgyUsage-macos-universal.zip`과 `SHA256SUMS.txt`를 내려받아 SHA-256 체크섬과 코드 서명(`codesign --verify --deep --strict`)을 검증한 뒤 `/Applications/AgyUsage.app`에 설치하고 quarantine 속성을 해제해 실행합니다.

<details>
<summary>소스에서 직접 빌드</summary>

```bash
git clone https://github.com/KimseungMoo/agy-usage.git
cd agy-usage
swift test
bash scripts/build-app.sh --install
```

로그인 시 자동 실행(`LaunchAgent`)까지 함께 등록하려면 `--enable-autostart` 옵션을 추가합니다.

```bash
bash scripts/build-app.sh --install --enable-autostart
```

`scripts/build-app.sh`가 수행하는 작업:

1. 릴리즈 Swift 바이너리를 빌드합니다(`swift build -c release`, `--universal --package-zip --package-dmg` 지정 시 `dist/AgyUsage-macos-universal.dmg`, `dist/AgyUsage-macos-universal.zip`, `dist/SHA256SUMS.txt` 생성).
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
  /Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-codex-once
  ```

</details>

## 사용법, 메뉴바 커스텀 및 단축키

- **에이전트 탭 (`Antigravity` | `Codex`)**: 팝오버에서 탭을 전환할 때 CLI를 호출하지 않으며, 메뉴바에는 항상 현재 선택한 에이전트의 사용량만 표시합니다.
  - **Antigravity**: 5시간 잔여율을 `G`(Gemini), `C`(Claude) 약어로 표시합니다(예: `G83 C86` 또는 `G83% C86%`).
  - **Codex**: `5h`(5시간), `w`(주간) 약어로 표시합니다(예: `5h:55 w:90` 또는 `5h 55% w 90%`).
- **에이전트별 메뉴바 커스텀 (`설정 → 메뉴바`)**: 에이전트마다 표시 방식(`항목`, `최저`, `아이콘`), 표시 항목(`G` / `C` 또는 `5h` / `w`), `% 기호 표시`를 따로 설정할 수 있습니다.
- **메뉴바 색상 설정 (`설정 → 메뉴바`)**: 다크·라이트 메뉴바 배경에 맞춰 대비가 자동 조정되는 기본 색상 프리셋(`기본`, `고대비`, `에메랄드`, `시안`)을 선택할 수 있습니다. `경고 색상 강조`(`≤50%` 주황, `≤20%` 빨강)를 켜면 임계치 이하에서 기본 색상보다 우선 적용됩니다.
- **언어 및 자동 실행 (`설정 → 일반`)**: 첫 실행 시 macOS 기본 언어를 감지하며 `한국어`와 `English` 실시간 전환, 로그인 시 자동 실행 토글을 지원합니다.

| 동작 | 입력 |
| --- | --- |
| 팝오버 토글 및 현재 에이전트 조건부 갱신 (60초 쿨다운) | `⌃ ⌥ U` (설정에서 변경 가능) |
| 현재 에이전트 수동 새로고침 (15초 쿨다운) | `⌘ R` 또는 새로고침 버튼 |
| 캐시 결과만 즉시 열기/닫기 | 메뉴바 아이콘 좌클릭 |
| 컨텍스트 메뉴 (열기, 새로고침, 종료) | 메뉴바 아이콘 우클릭 |
| 팝오버 닫기 | `Esc` 또는 바깥 영역 클릭 |
| 앱 종료 | `⌘ Q` 또는 설정 → 일반 → 앱 종료 |

## 갱신 동작, 권한 및 개인정보

### 수동 갱신 동작

AgyUsage는 앱 시작 시 자동 조회나 백그라운드 폴링을 하지 않습니다. 사용자가 직접 요청한 경우에만 현재 선택된 에이전트의 공식 CLI(`agy -p "/usage" --print-timeout 25s` 또는 단발 `codex app-server --listen stdio://` `account/rateLimits/read` 호출 후 즉시 종료)를 실행하며, 에이전트별 쿨다운과 중복 실행 방지를 적용합니다.

| 트리거 | CLI 호출 여부 | 동작 방식 |
| --- | --- | --- |
| 앱 시작 | 호출 안 함 | 디스크에 저장된 Antigravity·Codex 마지막 캐시만 로드 |
| 에이전트 탭 전환 (`Antigravity` ↔ `Codex`) | 호출 안 함 | 로컬 캐시 기준으로 팝오버 화면과 메뉴바 표시를 즉시 전환 |
| 메뉴바 아이콘 좌클릭 | 호출 안 함 | 캐시된 데이터로 팝오버를 즉시 열거나 닫음 |
| 글로벌 단축키 (`⌃ ⌥ U`) | 조건부 호출 | 현재 에이전트의 마지막 조회로부터 60초 이상 지났을 때만 1회 호출 |
| 새로고침 버튼 / `⌘ R` | 조건부 호출 | 현재 에이전트의 마지막 조회로부터 15초 이상 지났을 때만 1회 호출 |
| 조회 진행 중 재호출 | 호출 안 함 | 에이전트별로 중복 실행을 막고 기존 요청 완료를 대기 |

팝오버가 열려 있는 동안 동작하는 5초 간격 타이머는 상대 시각과 쿨다운 표시만 갱신하며 어떤 CLI도 호출하지 않습니다.

### 권한 및 개인정보

- **손쉬운 사용(Accessibility) 권한은 선택 사항입니다**: 권한을 허용하면 세션 최상위 `CGEventTap`으로 다른 글로벌 단축키 앱(예: Raycast)보다 먼저 단축키를 처리합니다. 허용하지 않아도 Carbon 글로벌 단축키 API(`GetEventDispatcherTarget()`)로 동작합니다. 앱은 설정된 단축키 입력만 확인하며 키 입력을 기록, 저장, 전송하지 않습니다.
- **민감 정보 미보관 및 로컬 저장**: 인증 정보나 토큰을 저장하거나 읽지 않으며, 앱 자체의 외부 네트워크 통신이나 텔레메트리가 없습니다. 모든 사용량 조회는 로컬 `agy` 또는 `codex` CLI에 위임합니다. 마지막 스냅샷만 `~/Library/Application Support/AgyUsage/last-usage.json`과 `last-codex-usage.json`에 저장하고, 앱 설정은 `UserDefaults`(`io.github.kimseungmoo.agy-usage`)에 보관합니다.

## 트러블슈팅

- **`swift test` 또는 `swift build` 시 `xcodebuild` / `SDKROOT` 오류가 나는 경우**:
  Xcode가 설치되어 있는데 Command Line Tools의 SDK 경로가 비어 있다면 `SDKROOT`를 직접 지정해 실행하세요.
  ```bash
  export SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  ```
- **`agy CLI를 찾을 수 없습니다` 또는 `codex CLI를 찾을 수 없습니다` 오류가 표시되는 경우**:
  `AgyRunner`는 `~/.local/bin/agy`, `~/.gemini/antigravity-cli/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, `PATH`를 탐색합니다. `CodexRunner`는 `~/.local/bin/codex`, `/opt/homebrew/bin/codex`, `/usr/local/bin/codex`, `~/.npm-global/bin/codex`, `~/.bun/bin/codex`, `~/.volta/bin/codex`, `PATH`를 탐색하며 launchd 환경에서도 `node`를 찾을 수 있도록 주요 Node 경로를 함께 보강합니다.
- **재빌드 후 단축키 우선순위가 풀린 경우**:
  `build-app.sh`가 ad-hoc 서명(`--sign -`)을 사용하므로 바이너리가 바뀌면 macOS가 손쉬운 사용 신뢰 상태를 초기화할 수 있습니다. **시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용**에서 `Antigravity Usage`를 한 번 껐다 켜면 앱을 재시작하지 않아도 2초 내에 `CGEventTap` 모드로 복귀합니다.

## 제거 방법

Homebrew로 설치한 경우:

```bash
brew uninstall --cask agy-usage
# 설정 파일, LaunchAgent, 캐시 데이터까지 모두 삭제하려면:
brew uninstall --cask --zap agy-usage
```

수동 제거 (DMG 또는 설치 스크립트로 설치한 경우):

```bash
launchctl bootout "gui/$(id -u)/io.github.kimseungmoo.agy-usage" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist
rm -rf /Applications/AgyUsage.app
rm -rf ~/Library/Application\ Support/AgyUsage
defaults delete io.github.kimseungmoo.agy-usage 2>/dev/null || true
```

## 라이선스 및 고지

이 프로젝트는 [MIT License](LICENSE)를 따릅니다.

> **안내**: AgyUsage는 개인이 제작한 비공식 오픈소스 유틸리티이며 Google, Antigravity 또는 OpenAI의 공식 제품이 아닙니다.
