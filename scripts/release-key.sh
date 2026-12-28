#!/bin/bash
# The key that signs releases. It lives in 1Password, and only the owner of Cropt runs this:
#   scripts/release-key.sh create   makes the key and its certificate, and saves them in 1Password
#   scripts/release-key.sh send     copies them from 1Password to the secrets of GitHub
#
# It needs the 1Password CLI (`brew install 1password-cli`). It never shows the key or its password,
# and keeps them only in memory. Never add `set -x` here. See docs/signing.md.
set -euo pipefail
cd "$(dirname "$0")/.."

item="Cropt release key"
repository="cristiano-pacheco/cropt"
environment="release"
# Newer versions than the one in macOS write files that macOS may not be able to import.
openssl=/usr/bin/openssl
fingerprint_file="Support/release-certificate.sha1"

fail() {
  echo "error: $*" >&2
  exit 1
}

disk=""
mount=""
clean_up() {
  if [[ -n "$disk" ]]; then
    # macOS does not eject it while it is mounted.
    umount -f "$disk" >/dev/null 2>&1 || true
    hdiutil detach "$disk" -force >/dev/null 2>&1 ||
      echo "warning: the key is still in memory on $disk. Restart your Mac to remove it" >&2
  fi
  if [[ -n "$mount" ]]; then rmdir "$mount" 2>/dev/null || true; fi
}
trap clean_up EXIT

# Moves to a new disk that exists only in memory, 8 MB large.
enter_memory_disk() {
  umask 077
  mount="$(mktemp -d)"
  disk="$(hdiutil attach -nomount ram://16384 | awk '{ print $1 }')"
  newfs_hfs "$disk" >/dev/null
  mount -t hfs -o nobrowse "$disk" "$mount"
  chmod 700 "$mount"
}

# How many items in 1Password have the name.
count_items() {
  local list
  list="$(op item list --format json)" || fail "1Password did not answer. Unlock it and try again"
  grep -cE "\"title\": *\"$item\"" <<<"$list" || true
}

# Prints the fingerprint of the certificate in the file $1, and fails unless the file also has its
# key. The file $2 has the password.
fingerprint_of() {
  local certificate wanted actual
  certificate="$("$openssl" pkcs12 -in "$1" -passin "file:$2" -nokeys 2>/dev/null)" || return 1
  wanted="$("$openssl" x509 -noout -pubkey <<<"$certificate")" || return 1
  actual="$("$openssl" pkcs12 -in "$1" -passin "file:$2" -nocerts -nodes 2>/dev/null |
    "$openssl" pkey -pubout)" || return 1
  [[ -n "$wanted" && "$wanted" == "$actual" ]] || return 1
  "$openssl" x509 -noout -fingerprint -sha1 <<<"$certificate" | cut -d= -f2 | tr -d :
}

# Reads the item $1 from 1Password into the files saved.p12 and saved-password in the folder $2.
read_item() {
  local vault id
  id="$(plutil -extract id raw - <<<"$1")"
  vault="$(plutil -extract vault.id raw - <<<"$1")"
  op read "op://$vault/$id/p12" | base64 --decode >"$2/saved.p12"
  op read --no-newline "op://$vault/$id/password" >"$2/saved-password"
}

create() {
  local fingerprint saved
  [[ "$(count_items)" == "0" ]] ||
    fail "1Password already has '$item'. A new key would cost every user a permission"
  enter_memory_disk

  "$openssl" rand -hex 32 | tr -d '\n' >"$mount/password"
  "$openssl" req -x509 -newkey rsa:3072 -sha256 -nodes -days 3650 -subj "/CN=Cropt Signing" \
    -addext "basicConstraints=critical,CA:false" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -keyout "$mount/key.pem" -out "$mount/certificate.pem" 2>/dev/null
  "$openssl" pkcs12 -export -inkey "$mount/key.pem" -in "$mount/certificate.pem" \
    -name "Cropt Signing" -passout "file:$mount/password" -out "$mount/new.p12"
  fingerprint="$(fingerprint_of "$mount/new.p12" "$mount/password")" ||
    fail "the new key does not work"

  # Through a pipe, because other programs can see the arguments of a command.
  saved="$({
    printf '{"title":"%s","category":"PASSWORD","fields":[' "$item"
    printf '{"id":"password","type":"CONCEALED","purpose":"PASSWORD","label":"password","value":"'
    cat "$mount/password"
    printf '"},{"id":"p12","type":"CONCEALED","label":"p12","value":"'
    base64 -i "$mount/new.p12" | tr -d '\n'
    printf '"},{"id":"fingerprint","type":"STRING","label":"fingerprint","value":"%s"}]}' \
      "$fingerprint"
  } | op item create --format json -)" || fail "1Password did not save the key"

  read_item "$saved" "$mount"
  [[ "$(fingerprint_of "$mount/saved.p12" "$mount/saved-password")" == "$fingerprint" ]] ||
    fail "the key in 1Password does not work. Delete '$item' there and try again"

  echo "$fingerprint" >"$fingerprint_file"
  echo "ok: 1Password has '$item', and $fingerprint_file has its public fingerprint"
}

send() {
  local rules saved
  [[ "$(count_items)" == "1" ]] || fail "1Password needs exactly one item called '$item'"
  # Without these, anyone who can push could read the key.
  [[ "$(gh api "repos/$repository" --jq .visibility)" == "public" ]] ||
    fail "the repository is private, so GitHub cannot protect the key yet"
  rules="$(gh api "repos/$repository/environments/$environment" \
    --jq '[.protection_rules[].type] | join(" ")' 2>/dev/null)" ||
    fail "GitHub has no environment called $environment"
  [[ "$rules" == *required_reviewers* && "$rules" == *branch_policy* ]] ||
    fail "the environment $environment needs a reviewer and a limit on branches and tags"

  enter_memory_disk
  saved="$(op item get "$item" --format json)" || fail "1Password did not give the key"
  read_item "$saved" "$mount"
  [[ "$(fingerprint_of "$mount/saved.p12" "$mount/saved-password")" == "$(<"$fingerprint_file")" ]] ||
    fail "the key in 1Password is not the one in $fingerprint_file"

  base64 -i "$mount/saved.p12" |
    gh secret set CROPT_SIGNING_P12_BASE64 -R "$repository" --env "$environment"
  gh secret set CROPT_SIGNING_P12_PASSWORD -R "$repository" --env "$environment" \
    <"$mount/saved-password"
  echo "ok: GitHub has both signing secrets"
}

case "${1:-}" in
  create | send)
    command -v op >/dev/null || fail "install the 1Password CLI: brew install 1password-cli"
    "$1"
    ;;
  *)
    echo "usage: scripts/release-key.sh create|send" >&2
    exit 64
    ;;
esac
