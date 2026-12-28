#!/bin/bash
# Uses the real app as a person does, and checks what comes out. Nobody at this Mac notices it.
#   scripts/e2e.sh              every scenario, at 1x and 2x
#   scripts/e2e.sh crop         those with "crop" in their name
#   scripts/e2e.sh --help       everything else
# Failures leave their pictures in .build/e2e. docs/end-to-end.md says how to write a scenario.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build --product CroptEndToEnd
exec "$(swift build --show-bin-path)/CroptEndToEnd" "$@"
