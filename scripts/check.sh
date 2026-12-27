#!/bin/bash
# The project check: formatting, build and tests. Stops at the first failure.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Format"
swift format lint --strict --recursive --parallel Package.swift Sources Tests
echo "==> Build"
swift build
echo "==> Test"
scripts/test.sh
echo "==> All checks passed"
