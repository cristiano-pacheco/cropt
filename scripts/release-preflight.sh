#!/bin/bash
# Decides how a release is built, before any slow step. The release workflow runs it with:
#   GITHUB_REF_TYPE, GITHUB_REF_NAME            set by GitHub
#   HAS_CERTIFICATE, HAS_CERTIFICATE_PASSWORD   "true" when each secret exists, never its value
#
# It also needs the history of main, so the checkout uses `fetch-depth: 0`.
#
# Prints `label`, `identity` and `prerelease`, one `name=value` per line. Messages go to stderr.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  echo "::error::$*" >&2
  exit 1
}

number='(0|[1-9][0-9]*)'
version="$(plutil -extract CFBundleShortVersionString raw Support/Info.plist)"
[[ "$version" =~ ^$number\.$number\.$number$ ]] || fail "Info.plist has no version such as 1.2.3"

# Without a tag this is a rehearsal: it builds a DMG and publishes nothing.
label="$version-rehearsal"
prerelease="true"
if [[ "$GITHUB_REF_TYPE" == "tag" ]]; then
  label="${GITHUB_REF_NAME#v}"
  [[ "$GITHUB_REF_NAME" =~ ^v$number\.$number\.$number(-[0-9A-Za-z]+(\.[0-9A-Za-z]+)*)?$ ]] ||
    fail "tag $GITHUB_REF_NAME is not like v1.2.3 or v1.2.3-beta.1"
  [[ "${label%%-*}" == "$version" ]] ||
    fail "tag $GITHUB_REF_NAME does not match version $version in Support/Info.plist"
  [[ "$label" == *-* ]] || prerelease="false"
fi

# Only code in main may get the certificate. The full name of the ref matters: a tag called
# "origin/main" would win over the short name.
main="refs/remotes/origin/main"
git rev-parse --verify --quiet "$main^{commit}" >/dev/null ||
  fail "the checkout has no $main. It needs fetch-depth: 0"
in_main=true
git merge-base --is-ancestor HEAD "$main" || in_main=false
[[ "$in_main" == "true" || "$GITHUB_REF_TYPE" != "tag" ]] ||
  fail "tag $GITHUB_REF_NAME is on a commit that is not in main"

case "$HAS_CERTIFICATE$HAS_CERTIFICATE_PASSWORD" in
  truetrue) identity="Cropt Signing" ;;
  falsefalse)
    # A stable release with another identity would cost every user the Screen Recording permission.
    [[ "$prerelease" == "true" ]] || fail "a stable release needs the signing secrets"
    identity="-"
    echo "::warning::No signing secrets. This DMG is signed ad-hoc." >&2
    ;;
  *) fail "only one of the two signing secrets is set" ;;
esac

# A rehearsal of another branch still builds, but without the certificate.
if [[ "$in_main" != "true" && "$identity" != "-" ]]; then
  identity="-"
  echo "::warning::This commit is not in main. The DMG is signed ad-hoc." >&2
fi

echo "label=$label"
echo "identity=$identity"
echo "prerelease=$prerelease"
