#!/bin/bash
# Builds, signs and verifies dist/Cropt.app.
#
#   scripts/bundle.sh              the app
#   scripts/bundle.sh CroptProbe   the technical checks, signed exactly like the app
#
# CROPT_SIGNING_IDENTITY picks the signing identity. Without it the build uses "Cropt Development"
# when that identity exists, and ad-hoc signing otherwise. Only a build signed with the release
# identity, "Cropt Signing", gets the bundle identifier of a release. See docs/signing.md.
set -euo pipefail
cd "$(dirname "$0")/.."

product="${1:-Cropt}"
case "$product" in
  Cropt | CroptProbe) ;;
  *)
    echo "usage: scripts/bundle.sh [Cropt|CroptProbe]" >&2
    exit 64
    ;;
esac

release_identity="Cropt Signing"
default_identity="Cropt Development"
if [[ -n "${CROPT_SIGNING_IDENTITY:-}" ]]; then
  identity="$CROPT_SIGNING_IDENTITY"
elif grep -qF "\"$default_identity\"" <<<"$(security find-identity -p codesigning)"; then
  identity="$default_identity"
else
  identity="-"
  echo "warning: ad-hoc signing. macOS forgets the Screen Recording permission on every build." >&2
  echo "warning: docs/signing.md shows how to create a stable identity." >&2
fi

swift build --configuration release --arch arm64 --product "$product"
binaries="$(swift build --configuration release --arch arm64 --show-bin-path)"

# Assemble apart, so a failed signature or check never leaves an app in dist/.
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
app="$staging/$product.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binaries/$product" "$app/Contents/MacOS/$product"
cp Support/Info.plist "$app/Contents/Info.plist"
cp LICENSE NOTICE Support/AppIcon.icns "$app/Contents/Resources/"
if [[ "$product" != "Cropt" ]]; then
  plutil -replace CFBundleExecutable -string "$product" "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string "$product" "$app/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "io.github.cristiano-pacheco.cropt.probe" \
    "$app/Contents/Info.plist"
elif [[ "$identity" != "$release_identity" ]]; then
  # A development build is another app for macOS: its own permission, settings and login item.
  plutil -replace CFBundleName -string "Cropt Development" "$app/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "io.github.cristiano-pacheco.cropt.dev" \
    "$app/Contents/Info.plist"
fi

codesign --force --options runtime --timestamp=none \
  --entitlements Support/Cropt.entitlements --sign "$identity" "$app"
scripts/verify-bundle.sh "$app"

mkdir -p dist
rm -rf "dist/$product.app"
mv "$app" "dist/$product.app"
echo "ok: dist/$product.app is $(plutil -extract CFBundleIdentifier raw "dist/$product.app/Contents/Info.plist")"
