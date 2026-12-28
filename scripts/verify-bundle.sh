#!/bin/bash
# Fails unless a signed app has the protections and requirements Cropt promises:
#   scripts/verify-bundle.sh dist/Cropt.app
set -euo pipefail

app="${1:?usage: scripts/verify-bundle.sh <app>}"

fail() {
  echo "error: $*" >&2
  exit 1
}

# The only entitlements Cropt may ever have. Adding one here is a security decision.
allowed='com.apple.security.app-sandbox
com.apple.security.files.user-selected.read-write
com.apple.security.files.bookmarks.app-scope'

codesign --verify --strict --verbose=2 "$app"

details="$(codesign --display --verbose=2 "$app" 2>&1)"
echo "$details"
grep -q 'flags=.*runtime' <<<"$details" || fail "Hardened Runtime is off"

entitlements="$(mktemp)"
trap 'rm -f "$entitlements"' EXIT
codesign --display --entitlements - --xml "$app" 2>/dev/null >"$entitlements"
[[ -s "$entitlements" ]] || fail "the app has no entitlements, so the App Sandbox is off"
plutil -p "$entitlements"

sandbox="$(plutil -extract 'com\.apple\.security\.app-sandbox' raw "$entitlements")" || sandbox=""
[[ "$sandbox" == "true" ]] || fail "App Sandbox is off"

keys="$(plutil -convert xml1 -o - "$entitlements" | sed -n 's|.*<key>\(.*\)</key>.*|\1|p')"
while IFS= read -r key; do
  grep -qxF "$key" <<<"$allowed" || fail "entitlement not allowed: $key"
done <<<"$keys"

[[ "$(lipo -archs "$app/Contents/MacOS/"*)" == "arm64" ]] || fail "not an arm64-only app"

# Info.plist is what Finder reads. The executable carries its own minimum, set by Package.swift.
minimum="$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")"
[[ "$minimum" == "26.0" ]] || fail "Info.plist asks for macOS $minimum, not 26.0"
minimum="$(vtool -show-build "$app/Contents/MacOS/"* | awk '$1 == "minos" { print $2 }')"
[[ "$minimum" == "26.0" ]] || fail "the executable was built for macOS $minimum, not 26.0"

icon="$(plutil -extract CFBundleIconFile raw "$app/Contents/Info.plist")" || icon=""
[[ -n "$icon" && -s "$app/Contents/Resources/$icon.icns" ]] || fail "the app has no icon"

echo "ok: App Sandbox on, Hardened Runtime on, no network entitlement, arm64 only, macOS 26 or newer"
