#!/usr/bin/env bash
set -euo pipefail

REPO="KimseungMoo/agy-usage"
ZIP_NAME="AgyUsage-macos-universal.zip"
CHECKSUM_NAME="SHA256SUMS.txt"
DEST_APP="/Applications/AgyUsage.app"
LEGACY_APP="$HOME/Applications/AgyUsage.app"
LABEL="io.github.kimseungmoo.agy-usage"
LEGACY_LABEL="com.sunmoo.agy-usage"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
PLIST_PATH="$LAUNCH_AGENTS_DIR/$LABEL.plist"
LEGACY_PLIST="$LAUNCH_AGENTS_DIR/$LEGACY_LABEL.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

VERSION="latest"
ENABLE_AUTOSTART=false
NO_LAUNCH=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Install prebuilt AgyUsage to /Applications/AgyUsage.app from GitHub Releases.

Options:
  --version <tag>     Install a specific release tag (default: latest)
  --enable-autostart  Register LaunchAgent to start AgyUsage at login
  --no-launch         Do not open AgyUsage after installing
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "Error: --version requires a tag value (e.g. v0.2.0)" >&2
        exit 1
      fi
      VERSION="$2"
      shift 2
      ;;
    --version=*)
      VERSION="${1#*=}"
      if [[ -z "$VERSION" ]]; then
        echo "Error: --version requires a tag value (e.g. v0.2.0)" >&2
        exit 1
      fi
      shift
      ;;
    --enable-autostart)
      ENABLE_AUTOSTART=true
      shift
      ;;
    --no-launch)
      NO_LAUNCH=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: AgyUsage supports macOS only." >&2
  exit 1
fi

MACOS_VERSION="$(sw_vers -productVersion)"
MACOS_MAJOR="${MACOS_VERSION%%.*}"
if [[ ! "$MACOS_MAJOR" =~ ^[0-9]+$ ]] || (( MACOS_MAJOR < 14 )); then
  echo "Error: macOS 14.0 (Sonoma) or later is required (detected: $MACOS_VERSION)." >&2
  exit 1
fi

if [[ ! -w /Applications ]]; then
  echo "Error: /Applications is not writable by $(whoami)." >&2
  echo "Download manually from https://github.com/$REPO/releases/latest or adjust /Applications permissions." >&2
  exit 1
fi

if [[ "$VERSION" == "latest" ]]; then
  BASE_URL="https://github.com/$REPO/releases/latest/download"
else
  BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading AgyUsage ($VERSION)..."
curl -fsSL "$BASE_URL/$ZIP_NAME" -o "$TMP_DIR/$ZIP_NAME"
curl -fsSL "$BASE_URL/$CHECKSUM_NAME" -o "$TMP_DIR/$CHECKSUM_NAME"

EXPECTED_SHA="$(awk -v target="$ZIP_NAME" '$2 == target || $2 == ("dist/" target) { print $1; exit }' "$TMP_DIR/$CHECKSUM_NAME")"
if [[ -z "$EXPECTED_SHA" ]]; then
  echo "Error: checksum entry for $ZIP_NAME not found in $CHECKSUM_NAME." >&2
  exit 1
fi

ACTUAL_SHA="$(shasum -a 256 "$TMP_DIR/$ZIP_NAME" | awk '{ print $1 }')"
if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
  echo "Error: SHA-256 checksum mismatch for $ZIP_NAME." >&2
  echo "  Expected: $EXPECTED_SHA" >&2
  echo "  Actual:   $ACTUAL_SHA" >&2
  exit 1
fi
echo "Verified SHA-256: $ACTUAL_SHA"

EXTRACT_DIR="$TMP_DIR/extracted"
mkdir -p "$EXTRACT_DIR"
ditto -x -k "$TMP_DIR/$ZIP_NAME" "$EXTRACT_DIR"

SOURCE_APP="$EXTRACT_DIR/AgyUsage.app"
if [[ ! -d "$SOURCE_APP" ]]; then
  echo "Error: AgyUsage.app not found inside $ZIP_NAME." >&2
  exit 1
fi
codesign --verify --deep --strict "$SOURCE_APP"

UID_NUM="$(id -u)"
HAD_EXISTING_PLIST=false
if [[ -f "$PLIST_PATH" ]]; then
  HAD_EXISTING_PLIST=true
fi

launchctl bootout "gui/$UID_NUM/$LEGACY_LABEL" 2>/dev/null || true
rm -f "$LEGACY_PLIST"
launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true

if pgrep -x "AgyUsage" >/dev/null 2>&1; then
  echo "Stopping running AgyUsage instance..."
  pkill -x "AgyUsage" || true
  sleep 0.5
fi

if [[ -e "$LEGACY_APP" ]]; then
  "$LSREGISTER" -u "$LEGACY_APP" 2>/dev/null || true
  rm -rf "$LEGACY_APP"
fi

rm -rf "$DEST_APP"
ditto "$SOURCE_APP" "$DEST_APP"
xattr -dr com.apple.quarantine "$DEST_APP" 2>/dev/null || true
codesign --verify --deep --strict "$DEST_APP"
touch "$DEST_APP"

"$LSREGISTER" -f -R "$DEST_APP" 2>/dev/null || true
mdimport "$DEST_APP" 2>/dev/null || true

if [[ "$ENABLE_AUTOSTART" == true || "$HAD_EXISTING_PLIST" == true ]]; then
  EXE_PATH="$DEST_APP/Contents/MacOS/AgyUsage"
  mkdir -p "$LAUNCH_AGENTS_DIR"
  cat > "$PLIST_PATH" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>AssociatedBundleIdentifiers</key>
    <array>
        <string>$LABEL</string>
    </array>
    <key>ProgramArguments</key>
    <array>
        <string>$EXE_PATH</string>
    </array>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
PLIST

  launchctl enable "gui/$UID_NUM/$LABEL"
  launchctl bootstrap "gui/$UID_NUM" "$PLIST_PATH"
  echo "LaunchAgent enabled & bootstrapped: $PLIST_PATH"
elif [[ "$NO_LAUNCH" == false ]]; then
  open -a "$DEST_APP"
fi

echo "Installed AgyUsage to $DEST_APP"
echo "Default shortcut: ^ Opt U (optional Accessibility access gives top-priority hook)."
