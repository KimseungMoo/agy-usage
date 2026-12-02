#!/usr/bin/env bash
set -euo pipefail

REPO="KimseungMoo/agy-usage"
TAP_REPO="KimseungMoo/homebrew-tap"
DMG_NAME="AgyUsage-macos-universal.dmg"

usage() {
  cat <<EOF
Usage: $(basename "$0") <tag> [dmg-sha256]

Update $TAP_REPO/Casks/agy-usage.rb for a published release tag (e.g. v0.2.4).
If [dmg-sha256] is omitted, downloads SHA256SUMS.txt from the release and extracts it.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage >&2
  exit 1
fi

TAG="$1"
if [[ "$TAG" != v* || ${#TAG} -lt 2 ]]; then
  echo "Error: release tag must start with 'v' (got: '$TAG')." >&2
  exit 1
fi
VERSION="${TAG#v}"

DMG_SHA="${2:-}"
if [[ -z "$DMG_SHA" ]]; then
  CHECKSUM_URL="https://github.com/$REPO/releases/download/$TAG/SHA256SUMS.txt"
  echo "Fetching $CHECKSUM_URL..."
  SUMS_CONTENT="$(curl -fsSL "$CHECKSUM_URL")"
  DMG_SHA="$(printf '%s\n' "$SUMS_CONTENT" | awk -v target="$DMG_NAME" '$2 == target || $2 == ("dist/" target) { print $1; exit }')"
fi

DMG_SHA="$(printf '%s' "$DMG_SHA" | tr '[:upper:]' '[:lower:]')"
if [[ ! "$DMG_SHA" =~ ^[0-9a-f]{64}$ ]]; then
  echo "Error: invalid or missing SHA-256 for $DMG_NAME: '$DMG_SHA'" >&2
  exit 1
fi

TAP_DIR="$(mktemp -d)"
trap 'rm -rf "$TAP_DIR"' EXIT

if [[ -n "${HOMEBREW_TAP_TOKEN:-}" ]]; then
  git clone --depth 1 "https://x-access-token:${HOMEBREW_TAP_TOKEN}@github.com/${TAP_REPO}.git" "$TAP_DIR"
else
  gh repo clone "$TAP_REPO" "$TAP_DIR" -- --depth 1
fi

mkdir -p "$TAP_DIR/Casks"

cat > "$TAP_DIR/Casks/agy-usage.rb" <<EOF
cask "agy-usage" do
  version "${VERSION}"
  sha256 "${DMG_SHA}"

  url "https://github.com/${REPO}/releases/download/v#{version}/${DMG_NAME}"
  name "AgyUsage"
  desc "Menu bar app for checking Antigravity and Codex quota usage on demand"
  homepage "https://github.com/${REPO}"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"

  app "AgyUsage.app"

  uninstall launchctl: "io.github.kimseungmoo.agy-usage",
            quit:      "io.github.kimseungmoo.agy-usage"

  zap trash: [
    "~/Library/Application Support/AgyUsage",
    "~/Library/LaunchAgents/io.github.kimseungmoo.agy-usage.plist",
    "~/Library/Preferences/io.github.kimseungmoo.agy-usage.plist",
  ]

  caveats <<~EOS
    AgyUsage is ad-hoc signed and not notarized with an Apple Developer ID.
    If macOS blocks the first launch, allow it in System Settings -> Privacy & Security
    or run:
      xattr -dr com.apple.quarantine /Applications/AgyUsage.app
  EOS
end
EOF

if ! git -C "$TAP_DIR" config user.name >/dev/null; then
  git -C "$TAP_DIR" config user.name "Seungmoo Kim"
fi
if ! git -C "$TAP_DIR" config user.email >/dev/null; then
  git -C "$TAP_DIR" config user.email "77320847+KimseungMoo@users.noreply.github.com"
fi

if [[ -z "$(git -C "$TAP_DIR" status --porcelain Casks/agy-usage.rb)" ]]; then
  echo "$TAP_REPO Casks/agy-usage.rb is already up to date ($VERSION)."
  exit 0
fi

git -C "$TAP_DIR" add Casks/agy-usage.rb
git -C "$TAP_DIR" commit -m "agy-usage ${VERSION}"
git -C "$TAP_DIR" push origin main
echo "Updated $TAP_REPO Casks/agy-usage.rb to $VERSION ($DMG_SHA)."
