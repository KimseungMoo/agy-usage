#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
XCODE_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"

if [[ -z "${SDKROOT:-}" && -d "$XCODE_SDK" ]]; then
  export SDKROOT="$XCODE_SDK"
fi

INSTALL=false
ENABLE_AUTOSTART=false
UNIVERSAL=false
PACKAGE_ZIP=false
PACKAGE_DMG=false
for arg in "$@"; do
  case "$arg" in
    --install)
      INSTALL=true
      ;;
    --enable-autostart)
      ENABLE_AUTOSTART=true
      ;;
    --universal)
      UNIVERSAL=true
      ;;
    --package-zip)
      PACKAGE_ZIP=true
      ;;
    --package-dmg)
      PACKAGE_DMG=true
      ;;
    *)
      echo "Unknown option: $arg" >&2
      echo "Usage: $0 [--install] [--enable-autostart] [--universal] [--package-zip] [--package-dmg]" >&2
      exit 1
      ;;
  esac
done

cd "$ROOT_DIR"

ICON_ICNS="$ROOT_DIR/Resources/AppIcon.icns"
if [[ ! -f "$ICON_ICNS" ]]; then
  echo "Generating AppIcon.icns..."
  ICON_PNG="$ROOT_DIR/Resources/AppIcon.png"
  ICONSET_DIR="$ROOT_DIR/AppIcon.iconset"
  swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICON_PNG"
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"
  for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$ICON_PNG" --out "$ICONSET_DIR/icon_${s}x${s}.png" >/dev/null
    d=$((s * 2))
    sips -z "$d" "$d" "$ICON_PNG" --out "$ICONSET_DIR/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET_DIR" -o "$ICON_ICNS"
  rm -rf "$ICONSET_DIR"
fi

if [[ "$UNIVERSAL" == true ]]; then
  echo "Building AgyUsage (release, universal arm64 + x86_64)..."
  swift build -c release --arch arm64 --arch x86_64
  BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
else
  echo "Building AgyUsage (release)..."
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
fi

BIN_PATH="$BIN_DIR/AgyUsage"

if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: release binary not found at $BIN_PATH" >&2
  exit 1
fi

if [[ "$UNIVERSAL" == true ]]; then
  LIPO_INFO="$(lipo -info "$BIN_PATH")"
  echo "$LIPO_INFO"
  if [[ "$LIPO_INFO" != *"arm64"* || "$LIPO_INFO" != *"x86_64"* ]]; then
    echo "Error: expected universal binary (arm64 + x86_64), got: $LIPO_INFO" >&2
    exit 1
  fi
fi

APP_BUNDLE="$ROOT_DIR/dist/AgyUsage.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/AgyUsage"
chmod +x "$MACOS_DIR/AgyUsage"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ICON_ICNS" "$RESOURCES_DIR/AppIcon.icns"
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

echo "Signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ "$UNIVERSAL" == true ]]; then
  ARCH_TAG="universal"
else
  ARCH_TAG="$(uname -m)"
fi

DMG_NAME="AgyUsage-macos-${ARCH_TAG}.dmg"
ZIP_NAME="AgyUsage-macos-${ARCH_TAG}.zip"
PACKAGED_FILES=()

if [[ "$PACKAGE_DMG" == true ]]; then
  DMG_PATH="$ROOT_DIR/dist/$DMG_NAME"
  rm -f "$DMG_PATH"
  (
    DMG_STAGE="$(mktemp -d)"
    trap 'rm -rf "$DMG_STAGE"' EXIT
    ditto "$APP_BUNDLE" "$DMG_STAGE/AgyUsage.app"
    ln -s /Applications "$DMG_STAGE/Applications"
    hdiutil create -volname "AgyUsage" -srcfolder "$DMG_STAGE" -ov -format UDZO -imagekey zlib-level=9 "$DMG_PATH"
  )
  PACKAGED_FILES+=("$DMG_NAME")
  echo "Packaged $DMG_PATH"
fi

if [[ "$PACKAGE_ZIP" == true ]]; then
  ZIP_PATH="$ROOT_DIR/dist/$ZIP_NAME"
  rm -f "$ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
  PACKAGED_FILES+=("$ZIP_NAME")
  echo "Packaged $ZIP_PATH"
fi

if [[ "$PACKAGE_DMG" == true || "$PACKAGE_ZIP" == true ]]; then
  rm -f "$ROOT_DIR/dist/SHA256SUMS.txt"
  (cd "$ROOT_DIR/dist" && shasum -a 256 "${PACKAGED_FILES[@]}" > SHA256SUMS.txt)
  echo "Checksums written to $ROOT_DIR/dist/SHA256SUMS.txt"
fi

LABEL="io.github.kimseungmoo.agy-usage"
LEGACY_LABEL="com.sunmoo.agy-usage"
UID_NUM="$(id -u)"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
PLIST_PATH="$LAUNCH_AGENTS_DIR/$LABEL.plist"
LEGACY_PLIST="$LAUNCH_AGENTS_DIR/$LEGACY_LABEL.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
DEST_APP="/Applications/AgyUsage.app"
LEGACY_APP="$HOME/Applications/AgyUsage.app"

if [[ "$INSTALL" == true ]]; then
  launchctl bootout "gui/$UID_NUM/$LEGACY_LABEL" 2>/dev/null || true
  rm -f "$LEGACY_PLIST"
  launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
  if pgrep -x "AgyUsage" >/dev/null 2>&1; then
    echo "Stopping running AgyUsage instance..."
    pkill -x "AgyUsage" || true
    sleep 0.5
  fi

  if [[ -e "$LEGACY_APP" ]]; then
    echo "Removing legacy bundle at $LEGACY_APP..."
    "$LSREGISTER" -u "$LEGACY_APP" 2>/dev/null || true
    rm -rf "$LEGACY_APP"
  fi

  rm -rf "$DEST_APP"
  ditto "$APP_BUNDLE" "$DEST_APP"
  codesign --verify --deep --strict "$DEST_APP"
  touch "$DEST_APP"

  # Remove staging bundle after install so Spotlight indexes only /Applications/AgyUsage.app.
  "$LSREGISTER" -u "$APP_BUNDLE" 2>/dev/null || true
  rm -rf "$APP_BUNDLE"

  "$LSREGISTER" -f -R "$DEST_APP" 2>/dev/null || true
  mdimport "$DEST_APP" 2>/dev/null || true
  echo "Installed to $DEST_APP"
fi

if [[ "$ENABLE_AUTOSTART" == true || ( "$INSTALL" == true && -f "$PLIST_PATH" ) ]]; then
  EXE_PATH="$DEST_APP/Contents/MacOS/AgyUsage"
  if [[ ! -x "$EXE_PATH" ]]; then
    echo "Error: installed executable not found at $EXE_PATH (pass --install with --enable-autostart)" >&2
    exit 1
  fi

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

  launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
  launchctl enable "gui/$UID_NUM/$LABEL"
  launchctl bootstrap "gui/$UID_NUM" "$PLIST_PATH"
  echo "LaunchAgent enabled & bootstrapped: $PLIST_PATH"
fi

echo "Done."
