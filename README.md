<div align="center">

<img src="Resources/AppIcon.png" width="88" alt="AgyUsage icon" />

# AgyUsage

A native macOS menu bar app for checking Antigravity CLI (`agy`) model quota usage on demand.

English | [Korean](README.ko.md)

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-18181B?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square)
![License MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)

</div>

---

AgyUsage displays your latest cached 5-hour remaining quota in the macOS menu bar and opens a popover with 5-hour and weekly usage breakdowns and local reset countdowns. It runs your local `agy` CLI only when you ask for a refresh.

<p align="center">
  <img src="docs/screenshot-en.png" width="300" alt="AgyUsage popover (English)" />
  <img src="docs/screenshot-ko.png" width="300" alt="AgyUsage popover (Korean)" />
</p>

## Requirements & Install

### Requirements

- **macOS 14.0 (Sonoma)** or later
- **Swift 6 / Xcode** (or Xcode Command Line Tools with Swift 6.0)
- **Antigravity CLI (`agy`)** installed and signed in (run `agy -p "/usage"` in a terminal once to verify)

### Install

```bash
git clone https://github.com/KimseungMoo/agy-usage.git
cd agy-usage
swift test
bash scripts/build-app.sh --install
```

Then open `/Applications/AgyUsage.app`.

To also register a per-user `LaunchAgent` (`~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`) so AgyUsage starts at login, opt in with `--enable-autostart`:

```bash
bash scripts/build-app.sh --install --enable-autostart
```

> **Note:** If `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist` already exists, running `bash scripts/build-app.sh --install` preserves and re-enables that existing LaunchAgent.

What `scripts/build-app.sh` does:

1. Builds the release Swift binary (`swift build -c release`).
2. Bundles `AgyUsage.app` with `Resources/Info.plist` and `Resources/AppIcon.icns`, and applies ad-hoc code signing (`codesign --force --deep --sign -`).
3. With `--install`, copies the app to `/Applications/AgyUsage.app` and refreshes LaunchServices / Spotlight metadata.
4. With `--enable-autostart` (or when a LaunchAgent plist already exists during `--install`), writes and bootstraps `~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`.

Other useful commands:

- Build a staging bundle (`dist/AgyUsage.app`) without installing:
  ```bash
  bash scripts/build-app.sh
  ```
- Run a single CLI quota check from the installed binary:
  ```bash
  /Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-once
  ```

## Usage & Shortcuts

- **Menu bar summary**: Shows the latest cached 5-hour remaining percentages (for example, `G88 C86`), or switch to icon-only mode in Settings.
- **Popover**: Displays 5-hour and weekly remaining bars, local reset countdowns, and an in-place Settings view that adapts to macOS Light and Dark appearance.
- **Language**: Auto-detects your macOS language on first launch and switches between English and Korean in Settings.
- **Launch at login**: Can be toggled on or off anytime in Settings.

| Action | Control |
| --- | --- |
| Toggle popover & check usage (60s cooldown) | `⌃ ⌥ U` (customizable in Settings) |
| Manual refresh while popover is open (15s cooldown) | `⌘ R` or Refresh button |
| Open/close popover with cached data only | Menu bar left-click |
| Context menu (Open, Refresh, Quit) | Menu bar right-click |
| Close popover | `Esc` or click outside |
| Quit app | `⌘ Q` or Settings → Quit |

## Refresh Behavior, Permissions & Privacy

### On-Demand Refresh Behavior

AgyUsage does not fetch on app startup and does not run background polling. It invokes your local `agy -p "/usage" --print-timeout 25s` command only on explicit user actions, with cooldowns and in-flight deduplication:

| Trigger | Invokes `agy`? | Behavior |
| --- | --- | --- |
| App launch | No | Loads the last cached snapshot from disk only |
| Menu bar left-click | No | Opens or closes the popover immediately with cached data |
| Global shortcut (`⌃ ⌥ U`) | Conditional | Fetches once only if at least 60s have elapsed since the last fetch; otherwise shows cached data |
| Refresh button / `⌘ R` | Conditional | Fetches once only if at least 15s have elapsed since the last fetch |
| Concurrent trigger while loading | No | Deduplicates in-flight calls and keeps the active request |

While the popover is open, a 5-second UI-only timer updates relative timestamps and cooldown labels without invoking `agy`.

### Permissions & Privacy

- **Accessibility is optional**: Granting it lets AgyUsage use a session-head `CGEventTap` so your shortcut takes precedence over other global shortcut apps (such as Raycast). Without Accessibility permission, AgyUsage falls back to the Carbon global hotkey API (`GetEventDispatcherTarget()`). AgyUsage checks only for the configured shortcut keystroke and never logs, stores, or transmits keyboard events.
- **No secrets & local-only storage**: AgyUsage does not store credentials or tokens, does not read auth files, and makes no direct network requests or telemetry calls. All quota lookups are delegated to your local `agy` CLI. Only the latest parsed snapshot is saved locally at `~/Library/Application Support/AgyUsage/last-usage.json`, and app preferences are stored in `UserDefaults` (`io.github.kimseungmoo.agy-usage`).

## Troubleshooting

- **`xcodebuild` / `SDKROOT` error during `swift test` or `swift build`**:
  If Command Line Tools points to a missing SDK path while Xcode is installed, set `SDKROOT` explicitly:
  ```bash
  export SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  ```
- **`agy CLI not found` (`binaryNotFound`)**:
  `AgyRunner` searches `~/.local/bin/agy`, `~/.gemini/antigravity-cli/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, and `PATH`. Verify that `which agy` resolves to an executable binary.
- **Shortcut priority resets after rebuilding**:
  Because `build-app.sh` applies ad-hoc code signing (`--sign -`), macOS may treat a rebuilt binary as changed for Accessibility trust. Toggle `AgyUsage` off and back on in **System Settings → Privacy & Security → Accessibility**; the app automatically returns to `CGEventTap` mode within 2 seconds without restarting.

## Uninstall

```bash
launchctl bootout "gui/$(id -u)/io.github.kimseungmoo.agy-usage" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist
rm -rf /Applications/AgyUsage.app
rm -rf ~/Library/Application\ Support/AgyUsage
defaults delete io.github.kimseungmoo.agy-usage 2>/dev/null || true
```

## License & Disclaimer

Released under the [MIT License](LICENSE).

> **Disclaimer**: AgyUsage is an independent, unofficial open-source utility and is not affiliated with, endorsed by, or sponsored by Google or Antigravity.
