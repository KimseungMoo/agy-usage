<div align="center">

<img src="Resources/AppIcon.png" width="88" alt="AgyUsage icon" />

# AgyUsage

A native macOS menu bar app for checking Antigravity (`agy`) and Codex (`codex`) quota usage on demand.

English | [한국어](README.ko.md)

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-18181B?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square)
![License MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)

</div>

---

AgyUsage switches cleanly between `Antigravity` and `Codex` tabs, shows only the selected agent's summary in the macOS menu bar, and opens a popover with 5-hour and weekly usage bars and local reset countdowns. It invokes your local CLIs only when you ask for a refresh.

<p align="center">
  <img src="docs/screenshot-en.png" width="300" alt="AgyUsage popover (English)" />
</p>

## Requirements & Install

### Requirements

- **macOS 14.0 (Sonoma)** or later (Apple Silicon & Intel Universal)
- **Antigravity CLI (`agy`)** and/or **Codex CLI (`codex`)** installed and signed in (`agy -p "/usage"` or `codex` working in terminal)
- *(Optional, only for building from source)* **Swift 6 / Xcode** (or Xcode Command Line Tools with Swift 6.0)

### Install

#### Homebrew

```bash
brew install --cask KimseungMoo/tap/agy-usage
```

To upgrade later:

```bash
brew upgrade --cask agy-usage
```

#### Direct Download (DMG)

Download `AgyUsage-macos-universal.dmg` from [GitHub Releases](https://github.com/KimseungMoo/agy-usage/releases/latest), open the disk image, and drag `AgyUsage.app` to `Applications`.

> Because `AgyUsage.app` is ad-hoc signed rather than Apple-notarized, installs via Homebrew or DMG may prompt Gatekeeper on first launch. Allow it in **System Settings → Privacy & Security** or run:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/AgyUsage.app
> ```

#### Install Script

```bash
curl -fsSL https://raw.githubusercontent.com/KimseungMoo/agy-usage/main/scripts/install.sh | bash
```

Pass `--enable-autostart` to also register a login `LaunchAgent` (`~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist`):

```bash
curl -fsSL https://raw.githubusercontent.com/KimseungMoo/agy-usage/main/scripts/install.sh | bash -s -- --enable-autostart
```

`install.sh` downloads `AgyUsage-macos-universal.zip` and `SHA256SUMS.txt` from [GitHub Releases](https://github.com/KimseungMoo/agy-usage/releases/latest), verifies the SHA-256 checksum and `codesign --verify --deep --strict`, installs to `/Applications/AgyUsage.app`, clears quarantine metadata, and launches the app.

<details>
<summary>Build from Source</summary>

```bash
git clone https://github.com/KimseungMoo/agy-usage.git
cd agy-usage
swift test
bash scripts/build-app.sh --install
```

Pass `--enable-autostart` to also register the login `LaunchAgent`:

```bash
bash scripts/build-app.sh --install --enable-autostart
```

What `scripts/build-app.sh` does:

1. Builds the release Swift binary (`swift build -c release`, or pass `--universal --package-zip --package-dmg` to emit `dist/AgyUsage-macos-universal.dmg`, `dist/AgyUsage-macos-universal.zip`, and `dist/SHA256SUMS.txt`).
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
  /Applications/AgyUsage.app/Contents/MacOS/AgyUsage --check-codex-once
  ```

</details>

## Usage, Menu Bar Customization & Shortcuts

- **Agent tabs (`Antigravity` | `Codex`)**: Switch tabs inside the popover without triggering any CLI call. The menu bar always shows only the selected agent's usage:
  - **Antigravity**: Uses `G` (Gemini) and `C` (Claude) 5-hour abbreviations (e.g., `G83 C86` or `G83% C86%`).
  - **Codex**: Uses `5h` and `w` window abbreviations (e.g., `5h:55 w:90` or `5h 55% w 90%`).
- **Per-agent Menu Bar customization (`Settings → Menu Bar`)**: Independently configure each agent's display mode (`Items`, `Min`, or `Icon`), individual metric toggles (`G` / `C` for Antigravity, `5h` / `w` for Codex), and `%` sign display.
- **Menu bar colors (`Settings → Menu Bar`)**: Choose a base color preset (`Default`, `Contrast`, `Emerald`, or `Cyan`) that adapts to dark and light menu bars, and optionally enable warning highlights (`≤50%` amber, `≤20%` red, overriding the base color when thresholds trigger).
- **Language & Launch at login (`Settings → General`)**: Auto-detects your macOS language on first launch (`English` / `한국어` live switch) and lets you toggle Launch at Login anytime.

| Action | Control |
| --- | --- |
| Toggle popover & check active agent (60s cooldown) | `⌃ ⌥ U` (customizable in Settings) |
| Manual refresh for active agent (15s cooldown) | `⌘ R` or Refresh button |
| Open/close popover with cached data only | Menu bar left-click |
| Context menu (Open, Refresh, Quit) | Menu bar right-click |
| Close popover | `Esc` or click outside |
| Quit app | `⌘ Q` or Settings → General → Quit |

## Refresh Behavior, Permissions & Privacy

### On-Demand Refresh Behavior

AgyUsage does not fetch on app startup and does not run background polling. It invokes only the active tab's official CLI (`agy -p "/usage" --print-timeout 25s` for Antigravity, or a one-shot `codex app-server --listen stdio://` `account/rateLimits/read` request for Codex that immediately terminates) on explicit user actions, with per-agent cooldowns and in-flight deduplication:

| Trigger | Invokes CLI? | Behavior |
| --- | --- | --- |
| App launch | No | Loads cached Antigravity and Codex snapshots from disk only |
| Switching tabs (`Antigravity` ↔ `Codex`) | No | Switches view and menu bar summary from local cache immediately |
| Menu bar left-click | No | Opens or closes the popover immediately with cached data |
| Global shortcut (`⌃ ⌥ U`) | Conditional | Fetches active agent once only if ≥ 60s elapsed since its last fetch |
| Refresh button / `⌘ R` | Conditional | Fetches active agent once only if ≥ 15s elapsed since its last fetch |
| Concurrent trigger while loading | No | Deduplicates in-flight calls per agent |

While the popover is open, a 5-second UI-only timer updates relative timestamps and cooldown labels without invoking any CLI.

### Permissions & Privacy

- **Accessibility is optional**: Granting it lets AgyUsage use a session-head `CGEventTap` so your shortcut takes precedence over other global shortcut apps (such as Raycast). Without Accessibility permission, AgyUsage falls back to the Carbon global hotkey API (`GetEventDispatcherTarget()`). AgyUsage inspects only the configured shortcut keystroke and never logs, stores, or transmits keyboard events.
- **No secrets & local-only storage**: AgyUsage does not store credentials or tokens, does not read auth files, and makes no direct network requests or telemetry calls. All quota lookups are delegated to your local `agy` or `codex` CLI. Cached snapshots are stored locally at `~/Library/Application Support/AgyUsage/last-usage.json` and `last-codex-usage.json`, and app preferences are stored in `UserDefaults` (`io.github.kimseungmoo.agy-usage`).

## Troubleshooting

- **`xcodebuild` / `SDKROOT` error during `swift test` or `swift build`**:
  If Command Line Tools points to a missing SDK path while Xcode is installed, set `SDKROOT` explicitly:
  ```bash
  export SDKROOT="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
  ```
- **`agy CLI not found` or `codex CLI not found`**:
  `AgyRunner` checks `~/.local/bin/agy`, `~/.gemini/antigravity-cli/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, and `PATH`. `CodexRunner` checks `~/.local/bin/codex`, `/opt/homebrew/bin/codex`, `/usr/local/bin/codex`, `~/.npm-global/bin/codex`, `~/.bun/bin/codex`, `~/.volta/bin/codex`, and `PATH` (including common Node manager paths for `#!/usr/bin/env node`).
- **Shortcut priority resets after rebuilding**:
  Because `build-app.sh` applies ad-hoc code signing (`--sign -`), macOS may treat a rebuilt binary as changed for Accessibility trust. Toggle `Antigravity Usage` off and back on in **System Settings → Privacy & Security → Accessibility**; the app automatically returns to `CGEventTap` mode within 2 seconds without restarting.

## Uninstall

If installed via Homebrew:

```bash
brew uninstall --cask agy-usage
# Remove app support data, LaunchAgent, and preferences too:
brew uninstall --cask --zap agy-usage
```

Manual uninstall (or to clean up a script/DMG install completely):

```bash
launchctl bootout "gui/$(id -u)/io.github.kimseungmoo.agy-usage" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist
rm -rf /Applications/AgyUsage.app
rm -rf ~/Library/Application\ Support/AgyUsage
defaults delete io.github.kimseungmoo.agy-usage 2>/dev/null || true
```

## License & Disclaimer

Released under the [MIT License](LICENSE).

> **Disclaimer**: AgyUsage is an independent, unofficial open-source utility and is not affiliated with, endorsed by, or sponsored by Google, Antigravity, or OpenAI.
