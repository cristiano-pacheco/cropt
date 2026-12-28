#!/bin/bash
# Builds the installer, checks it and writes its SHA-256:
#   scripts/dmg.sh                dist/Cropt-<version in Info.plist>.dmg
#   scripts/dmg.sh 0.2.0-beta.1   dist/Cropt-0.2.0-beta.1.dmg
#
# The release workflow runs this same script. See docs/releasing.md.
set -euo pipefail
cd "$(dirname "$0")/.."

label="${1:-$(plutil -extract CFBundleShortVersionString raw Support/Info.plist)}"
if [[ ! "$label" =~ ^[0-9A-Za-z.-]+$ ]]; then
  echo "usage: scripts/dmg.sh [version]" >&2
  exit 64
fi

scripts/bundle.sh

staging="$(mktemp -d)"
mounted=""
clean_up() {
  if [[ -n "$mounted" ]]; then
    hdiutil detach "$staging/mount" -force >/dev/null || true
  fi
  rm -rf "$staging"
}
trap clean_up EXIT

mkdir "$staging/contents" "$staging/mount"
ditto dist/Cropt.app "$staging/contents/Cropt.app"
ln -s /Applications "$staging/contents/Applications"
hdiutil create -volname "Cropt" -srcfolder "$staging/contents" -fs HFS+ -format UDZO \
  "$staging/Cropt.dmg"

# Check the app that people will copy out of the DMG, not the one that went in.
hdiutil verify "$staging/Cropt.dmg"
hdiutil attach "$staging/Cropt.dmg" -readonly -nobrowse -mountpoint "$staging/mount" >/dev/null
mounted=yes
scripts/verify-bundle.sh "$staging/mount/Cropt.app"
[[ "$(readlink "$staging/mount/Applications")" == "/Applications" ]] || {
  echo "error: the DMG has no link to the Applications folder" >&2
  exit 1
}
# Another certificate can have the same name, so a release is checked by fingerprint.
if [[ "${CROPT_SIGNING_IDENTITY:-}" == "Cropt Signing" ]]; then
  requirement="identifier \"io.github.cristiano-pacheco.cropt\""
  requirement+=" and certificate leaf = H\"$(<Support/release-certificate.sha1)\""
  codesign --verify --strict -R="$requirement" "$staging/mount/Cropt.app" || {
    echo "error: the app does not have the identifier and certificate of a release" >&2
    exit 1
  }
  echo "ok: signed with the release certificate"
fi
# This line must stay the same between releases, or macOS forgets the Screen Recording permission.
codesign --display --requirements - "$staging/mount/Cropt.app"
# Spotlight can hold a new volume for a moment, so a busy one is detached by force.
hdiutil detach "$staging/mount" >/dev/null || hdiutil detach "$staging/mount" -force >/dev/null
mounted=""

dmg="Cropt-$label.dmg"
mv -f "$staging/Cropt.dmg" "dist/$dmg"
# Written from inside dist/, so the file holds a bare name and `shasum --check` works anywhere.
(cd dist && shasum -a 256 "$dmg" | tee "$dmg.sha256")
echo "ok: dist/$dmg"
