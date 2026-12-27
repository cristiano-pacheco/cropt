#!/bin/bash
# Runs one technical check inside a signed, sandboxed app:
#   scripts/probe.sh capture   needs the Screen Recording permission for CroptProbe
#   scripts/probe.sh freeze    needs the same permission; measures the delay of Frozen Screen
#   scripts/probe.sh hotkey    needs someone to press Option+Shift+4
#
# The app is built once and then reused, because an ad-hoc rebuild loses the permission.
# Use --rebuild to build it again.
set -euo pipefail
cd "$(dirname "$0")/.."

mode="${1:-}"
option="${2:-}"
case "$mode$option" in
  capture | freeze | hotkey | capture--rebuild | freeze--rebuild | hotkey--rebuild) ;;
  *)
    echo "usage: scripts/probe.sh capture|freeze|hotkey [--rebuild]" >&2
    exit 64
    ;;
esac

app="$PWD/dist/CroptProbe.app"
if [[ ! -d "$app" || "$option" == "--rebuild" ]]; then
  scripts/bundle.sh CroptProbe
fi

if [[ "$mode" == "hotkey" ]]; then
  echo "Press Option+Shift+4 within 30 seconds."
fi

# `open` makes CroptProbe answer for its own permissions instead of borrowing the terminal's.
output="$(mktemp)"
trap 'rm -f "$output"' EXIT
open -n -W --stdout "$output" --stderr "$output" "$app" --args "$mode"
cat "$output"
grep -q 'PASSED' "$output"
