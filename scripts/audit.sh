#!/bin/bash
# Checks the scripts and workflows, and looks for secrets in the whole git history.
# On a Mac: brew install actionlint gitleaks shellcheck zizmor
# With GH_TOKEN set, zizmor also asks GitHub about known flaws in the pinned actions.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Scripts"
shellcheck scripts/*.sh
echo "==> Workflows"
actionlint
zizmor --no-progress .
echo "==> Secrets"
# -m also reads the changes that only a merge commit has.
gitleaks git --no-banner --redact --log-opts="--all -m" .
echo "==> The audit passed"
