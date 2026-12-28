#!/bin/bash
# Puts the signing certificate in a throwaway keychain on a GitHub runner. It refuses to run
# anywhere else, so it cannot touch the keychain of a developer's Mac.
#
# Reads CROPT_SIGNING_P12_BASE64 and CROPT_SIGNING_P12_PASSWORD. Never add `set -x` here.
set -euo pipefail
cd "$(dirname "$0")/.."

# The public SHA-1 fingerprint of the release certificate. macOS ties the Screen Recording
# permission to it, so another certificate with the same name must not sign a release.
expected="$(<Support/release-certificate.sha1)"
[[ "$expected" =~ ^[0-9A-F]{40}$ ]] || {
  echo "error: Support/release-certificate.sha1 does not hold a SHA-1 fingerprint" >&2
  exit 1
}

if [[ "${GITHUB_ACTIONS:-}" != "true" || "${RUNNER_ENVIRONMENT:-}" != "github-hosted" ]]; then
  echo "error: this script only runs on a GitHub-hosted runner" >&2
  exit 1
fi

umask 077
certificate="$RUNNER_TEMP/signing.p12"
keychain="$RUNNER_TEMP/signing.keychain-db"
trap 'rm -f "$certificate"' EXIT
keychain_password="$(openssl rand -hex 32)"
echo "::add-mask::$keychain_password"

printf "%s" "$CROPT_SIGNING_P12_BASE64" | base64 --decode >"$certificate"

security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
# Only codesign may use the key, and `-x` stops anyone from exporting it again.
security import "$certificate" -k "$keychain" -f pkcs12 -x \
  -P "$CROPT_SIGNING_P12_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s \
  -k "$keychain_password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" login.keychain-db

grep -qF "$expected \"Cropt Signing\"" <<<"$(security find-identity -p codesigning "$keychain")" || {
  echo "error: the secret does not hold the release certificate and its key" >&2
  exit 1
}
echo "ok: the signing identity is ready"
