<div align="center">

<img src="Resources/AppIcon.png" width="88" alt="AgyUsage icon" />

# AgyUsage

A lightweight, native macOS menu bar utility for checking Antigravity CLI (`agy`) model quota usage strictly on demand.

English | [한국어](README.ko.md)

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-18181B?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square)
![License MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)

</div>

---

<p align="center">
  <img src="docs/screenshot-en.png" width="300" alt="AgyUsage popover (English)" />
  <img src="docs/screenshot-ko.png" width="300" alt="AgyUsage popover (Korean)" />
</p>

## Features

- **Always-Visible Menu Bar Summary**: Displays the latest cached 5-hour remaining quota right in the macOS menu bar (for example, `G88 C86`), with a toggle to show the icon only.
- **Top-Priority Global Shortcut Popover**: Press `⌃ ⌥ U` from anywhere to toggle the popover. When Accessibility permission is granted, a session-head `CGEventTap` intercepts the shortcut before global launchers; without Accessibility permission, it falls back cleanly to a Carbon global hotkey.
- **Policy-Safe On-Demand Checks**: Never polls in the background and never calls `agy` on app launch. Runs only the official `agy -p "/usage"` CLI when explicitly requested, with built-in cooldown guards.
- **Native Adaptive Dark/Light UI**: Clean SwiftUI + AppKit popover matching macOS Light and Dark appearances with tabular numbers, 5-hour and weekly progress bars, local reset countdowns, and a flicker-free in-place settings view.
- **Korean / English Switch**: Auto-detects your macOS preferred language on first launch and lets you switch live between `한국어` and `English` inside Settings.
- **Launch at Login**: Registers a per-user `LaunchAgent` (`~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`) so the app starts automatically after reboot and can be toggled from Settings.

## Policy Compliance & Rate-Limit Protection

AgyUsage is designed to avoid excessive or automated backend requests. It never probes undocumented internal endpoints or token files, and only invokes the official `agy -p "/usage" --print-timeout 25s` command under strict user-triggered rules:

| Trigger | Invokes `agy`? | Behavior |
| --- | --- | --- |
| App launch | No | Loads last cached snapshot from disk only |
| Menu bar left-click | No | Opens or closes the popover immediately with cached data |
| Global shortcut (`⌃ ⌥ U`) | Conditional | Fetches once only if ≥ 60s have elapsed since last fetch; otherwise shows cache |
| Refresh button / `⌘ R` | Conditional | Fetches once only if ≥ 15s have elapsed since last fetch |
| Concurrent trigger while loading | No | Deduplicates in-flight calls and keeps the active request |

While the popover is open, a local UI-only timer ticks every 5 seconds solely to refresh relative time labels (such as "2분 전 확인") and cooldown states.

## Shortcuts & Controls

| Action | Control |
| --- | --- |
| Toggle popover & check usage (60s cooldown) | `⌃ ⌥ U` (customizable in Settings) |
| Manual refresh while popover is open (15s cooldown) | `⌘ R` or Refresh button |
| Open/close popover with cached data only | Menu bar left-click |
| Context menu (Open, Refresh, Quit) | Menu bar right-click |
| Close popover | `Esc` or click outside |
| Quit app | `⌘ Q` or Settings → Quit |

## Prerequisites

- **macOS 14.0 (Sonoma)** or later
- **Swift 6 / Xcode** (or Xcode Command Line Tools compatible with Swift 6.0)
- **Antigravity CLI (`agy`)** installed and authenticated (run `agy -p "/usage"` once in terminal to verify)

## Installation & Usage

```bash
git clone https://github.com/KimseungMoo/agy-usage.git
cd agy-usage
swift test
bash scripts/build-app.sh --install --enable-autostart
```

What `scripts/build-app.sh --install --enable-autostart` does:
1. Builds the release Swift binary (`swift build -c release`).
2. Bundles `AgyUsage.app` with `Resources/Info.plist` and `Resources/AppIcon.icns` and applies ad-hoc code signing (`codesign --force --deep --sign -`).
3. Installs to `/Applications/AgyUsage.app` and refreshes LaunchServices / Spotlight metadata.
4. Writes and bootstraps `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist` so the app launches immediately and on reboot.

Optional flags:
- Build staging bundle (`dist/AgyUsage.app`) without installing: `bash scripts/build-app.sh`
- Install without enabling auto-launch: `bash scripts/build-app.sh --install`
- Run a single CLI check from the installed binary:
  ```bash
  /Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-once
  ```

## Permissions & Privacy

- **Accessibility (`손쉬운 사용`)**: Optional. Needed only if you want `CGEventTap` to intercept `⌃ ⌥ U` ahead of other global shortcut apps (such as Raycast). When disabled, AgyUsage automatically uses the Carbon hotkey API (`GetEventDispatcherTarget()`). AgyUsage inspects only the matching shortcut keystroke and never logs, stores, or transmits keyboard events.
- **Local Storage**: The latest parsed snapshot is saved locally at `~/Library/Application Support/AgyUsage/last-usage.json`. No telemetry or external network connections are made by the app itself; all quota lookups are delegated to your local `agy` CLI binary.

## Project Structure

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
│   │   ├── AgyRunner.swift       # Locates and executes `agy -p "/usage"`
│   │   ├── AppLanguage.swift     # Korean/English preference & locale default
│   │   ├── QuotaModels.swift     # Quota group, window, and summary models
│   │   ├── UsageParser.swift     # ANSI/spinner cleaner, TTY & tab-ISO parser
│   │   └── UsagePolicy.swift     # Cooldown rules & atomic JSON cache store
│   └── AgyUsageApp/
│       ├── AppDelegate.swift     # Status bar item, popover lifecycle, key monitors
│       ├── AppStrings.swift      # Localized Korean/English UI strings
│       ├── HotKeyManager.swift   # Session-head CGEventTap + Carbon fallback
│       ├── LaunchAgentManager.swift
│       ├── OrcaTheme.swift       # Adaptive Light/Dark palette
│       ├── ShortcutRecorderView.swift
│       ├── UsagePopoverView.swift
│       ├── UsageStore.swift
│       └── main.swift            # GUI entry point + `--check-once` mode
├── Tests/
│   └── AgyUsageCoreTests/
│       └── UsageCoreTests.swift
└── scripts/
    ├── build-app.sh
    └── generate-icon.swift
```

## Uninstall

```bash
launchctl bootout "gui/$(id -u)/io.github.kimseungmoo.agy-usage" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist
rm -rf /Applications/AgyUsage.app
rm -rf ~/Library/Application\ Support/AgyUsage
defaults delete io.github.kimseungmoo.agy-usage 2>/dev/null || true
```

## Troubleshooting

- **`xcodebuild` / `SDKROOT` error during `swift test` or `swift build`**:
  If Command Line Tools points to a missing SDK path while Xcode is installed, set `SDKROOT` explicitly:
  ```bash
  export SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  ```
- **`agy CLI를 찾을 수 없습니다` (`binaryNotFound`)**:
  `AgyRunner` checks `~/.local/bin/agy`, `~/.gemini/antigravity-cli/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, and `PATH`. Verify `which agy` resolves to an executable binary.
- **Shortcut priority resets after rebuilding**:
  Because `build-app.sh` uses ad-hoc code signing (`--sign -`), macOS may treat a newly rebuilt binary as changed for Accessibility trust. Toggle `AgyUsage` off and back on in **System Settings → Privacy & Security → Accessibility**; the app switches back to top-priority mode automatically within 2 seconds without restarting.

## License & Disclaimer

Released under the [MIT License](LICENSE).

> **Disclaimer**: AgyUsage is an independent, unofficial open-source utility and is not affiliated with, endorsed by, or sponsored by Google or Antigravity.
