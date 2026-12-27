#!/bin/bash
# Decides how a release is built, before any slow step. The release workflow runs it with:
#   GITHUB_REF_TYPE, GITHUB_REF_NAME            set by GitHub
#   HAS_CERTIFICATE, HAS_CERTIFICATE_PASSWORD   "true" when each secret exists, never its value
#
# Prints `label`, `identity` and `prerelease`, one `name=value` per line. Messages go to stderr.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  echo "::error::$*" >&2
  exit 1
}

number='(0|[1-9][0-9]*)'
version="$(sed -n '/CFBundleShortVersionString/{n;s|.*<string>\(.*\)</string>.*|\1|p;}' Support/Info.plist)"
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

echo "label=$label"
echo "identity=$identity"
echo "prerelease=$prerelease"
