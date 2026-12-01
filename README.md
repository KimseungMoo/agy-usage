# AgyUsage

Antigravity CLI(`agy`)의 모델 잔여 사용량을 확인하는 macOS 메뉴바 전용 앱입니다.

## 주요 특징

- **메뉴바 상시 노출**: 마지막 조회 기준 5시간 잔여율을 메뉴바에 간단히 표시합니다(예: `G88 C86`). 설정에서 숫자 숨기기도 가능합니다.
- **최상위 글로벌 단축키 팝오버**: 기본 단축키 `⌃⌥U`를 누르면 메뉴바 아래에 팝오버가 열립니다. 손쉬운 사용(Accessibility) 권한을 허용하면 세션 최상위 `CGEventTap`으로 다른 앱보다 먼저 단축키를 가로채며, 권한 허용 전에는 Carbon 글로벌 단축키로 동작합니다. 팝오버가 열린 상태에서는 `⌘R`(새로고침), `Esc`(닫기), `⌘Q`(종료)를 지원합니다.
- **정책 준수 수동 호출**: 백그라운드 자동 폴링이나 앱 시작 시 자동 호출 없이, 필요한 시점에만 공식 `agy -p "/usage"` 명령을 1회 호출합니다.
  - 메뉴바 아이콘 클릭: 호출 없이 캐시된 결과를 바로 표시
  - 단축키(`⌃⌥U`): 마지막 조회로부터 60초가 지난 경우에만 1회 갱신, 이내면 캐시 즉시 표시
  - 수동 새로고침 버튼 / `⌘R`: 진행 중인 요청이 없고 15초가 지났을 때 1회 갱신
- **재부팅 자동 실행**: 사용자 `LaunchAgent`(`~/Library/LaunchAgents/com.sunmoo.agy-usage.plist`)로 로그인 시 `/Applications/AgyUsage.app`이 자동 실행되며 팝오버 설정에서도 켜고 끌 수 있습니다.
- **Orca 톤의 다크/라이트 UI**: 시스템 화면 모드에 맞춰 중립 배경, 얇은 테두리 카드, 고정폭 수치 및 리셋 시각 카운트다운을 표시합니다.

## 프로젝트 구조

- `Sources/AgyUsageCore`: `/usage` 출력 파서, 호출 정책, 로컬 캐시 저장소, `agy` 실행기
- `Sources/AgyUsageApp`: 메뉴바 상태 아이템, `CGEventTap` 및 Carbon 글로벌 단축키, `LaunchAgent` 관리, SwiftUI 팝오버 UI
- `Tests/AgyUsageCoreTests`: 파서, 쿨다운 정책, 캐시, 실행기 단위 테스트
- `Resources`: `Info.plist`, 앱 아이콘(`AppIcon.icns`, `AppIcon.png`)
- `scripts/generate-icon.swift`: 1024px Orca 톤 앱 아이콘 PNG 생성 스크립트
- `scripts/build-app.sh`: 릴리즈 빌드, `.app` 번들 생성, 서명, `/Applications/AgyUsage.app` 설치, Spotlight 색인 갱신 및 자동 실행 등록 스크립트

## 빌드 및 설치

```bash
cd ~/Documents/GitHub/agy-usage
SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk" swift test
bash scripts/build-app.sh --install --enable-autostart
```

최상위 단축키 우선순위를 적용하려면 **시스템 설정 > 개인정보 보호 및 보안 > 손쉬운 사용**에서 `AgyUsage`를 허용해 주세요(허용 즉시 재시작 없이 최상위 모드로 전환됩니다).

단발 CLI 검증:

```bash
/Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-once
```

로컬 캐시는 `~/Library/Application Support/AgyUsage/last-usage.json`에 저장됩니다.
