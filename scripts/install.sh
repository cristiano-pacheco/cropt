#!/bin/bash
# Installs the latest release of Cropt in /Applications, or updates it:
#   curl -fsSL https://raw.githubusercontent.com/cristiano-pacheco/cropt/main/scripts/install.sh | bash
# For another version, end the line with: bash -s -- 1.2.3
#
# It checks the SHA-256 of the download and that the app has the certificate of Cropt's releases.
# It never asks for a password and changes no security setting of macOS.
set -euo pipefail

repository="cristiano-pacheco/cropt"
identifier="io.github.cristiano-pacheco.cropt"
applications="/Applications"

fail() {
  echo "error: $*" >&2
  exit 1
}

download() {
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --retry 2 "$@"
}

folder=""
is_mounted=""
incoming=""
clean_up() {
  if [[ -n "$is_mounted" ]]; then
    hdiutil detach "$folder/mount" -force >/dev/null 2>&1 || true
  fi
  if [[ -n "$incoming" ]]; then rm -rf "$incoming"; fi
  if [[ -n "$folder" ]]; then rm -rf "$folder"; fi
}

# Everything is in a function that the last line calls, so half a download does nothing.
main() {
  local app="$applications/Cropt.app" version="${1:-}" address certificate dmg

  [[ "$(uname -s)" == "Darwin" ]] || fail "Cropt is an app for macOS"
  [[ "$(sysctl -in hw.optional.arm64)" == "1" ]] || fail "Cropt needs a Mac with Apple Silicon"
  [[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]] || fail "Cropt needs macOS 26 or newer"
  [[ -w "$applications" ]] || fail "this user may not change $applications. Use an administrator"

  if [[ -z "$version" ]]; then
    address="$(download --output /dev/null --write-out '%{url_effective}' \
      "https://github.com/$repository/releases/latest")" || fail "GitHub shows no release of Cropt"
    [[ "$address" == */releases/tag/v* ]] || fail "Cropt has no release yet"
    version="${address##*/}"
  fi
  version="${version#v}"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || fail "'$version' is not a version"

  folder="$(mktemp -d)"
  trap clean_up EXIT
  dmg="Cropt-$version.dmg"
  echo "Downloading Cropt $version"
  address="https://github.com/$repository/releases/download/v$version"
  download --output "$folder/$dmg" "$address/$dmg" || fail "there is no Cropt $version to download"
  download --output "$folder/$dmg.sha256" "$address/$dmg.sha256" || fail "the SHA-256 is missing"
  certificate="$(download \
    "https://raw.githubusercontent.com/$repository/main/Support/release-certificate.sha1")" ||
    fail "the fingerprint of the certificate is missing"
  [[ "$certificate" =~ ^[0-9A-F]{40}$ ]] || fail "the fingerprint of the certificate is not valid"

  echo "Checking it"
  [[ "$(awk 'NR == 1 { print $1 }' "$folder/$dmg.sha256")" == \
    "$(shasum -a 256 "$folder/$dmg" | awk '{ print $1 }')" ]] || fail "the download is damaged"
  mkdir "$folder/mount"
  hdiutil attach "$folder/$dmg" -readonly -nobrowse -mountpoint "$folder/mount" >/dev/null ||
    fail "macOS cannot open the download"
  is_mounted=yes
  ditto "$folder/mount/Cropt.app" "$folder/Cropt.app"
  codesign --verify --strict \
    -R="identifier \"$identifier\" and certificate leaf = H\"$certificate\"" \
    "$folder/Cropt.app" 2>/dev/null || fail "the app is not signed as a release of Cropt"

  # It may hold captures that are not saved, so only the user quits it.
  if pgrep -xq Cropt; then fail "Cropt is open. Quit it and run this again"; fi

  # Copy first, and swap only once the new app is complete.
  incoming="$applications/.Cropt-$$.app"
  ditto "$folder/Cropt.app" "$incoming" || fail "Cropt could not be copied to $applications"
  if [[ -e "$app" ]]; then
    mv "$app" "$folder/old.app" || fail "the old Cropt in $applications could not be replaced"
  fi
  if ! mv "$incoming" "$app"; then
    if [[ -e "$folder/old.app" ]]; then mv "$folder/old.app" "$app"; fi
    fail "Cropt could not be moved to $applications"
  fi

  echo "Cropt $version is in $applications"
  echo "It has an icon in the menu bar. At the first capture, macOS asks for Screen Recording:"
  echo "allow it, then quit Cropt and open it again."
  open "$app"
}

main "$@"
