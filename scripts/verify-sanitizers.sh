#!/bin/bash
# Proves that the thread and address sanitizers work here, with or without Xcode:
#   1. a throwaway package with one deliberate bug per sanitizer must be reported;
#   2. Cropt's own tests must pass under both.
set -euo pipefail
cd "$(dirname "$0")/.."

fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/Tests/BugTests"
cat >"$fixture/Package.swift" <<'SWIFT'
// swift-tools-version: 6.2
import PackageDescription
let package = Package(
  name: "Bugs",
  platforms: [.macOS(.v26)],
  targets: [.testTarget(name: "BugTests")]
)
SWIFT
cat >"$fixture/Tests/BugTests/BugTests.swift" <<'SWIFT'
import Dispatch
import Testing

final class SharedValue: @unchecked Sendable { var value = 0 }

@Test func thread() {
  let shared = SharedValue()
  DispatchQueue.concurrentPerform(iterations: 1000) { _ in shared.value += 1 }
  #expect(shared.value > 0)
}

@Test func address() {
  let bytes = UnsafeMutablePointer<UInt8>.allocate(capacity: 8)
  bytes.initialize(repeating: 1, count: 8)
  bytes.deallocate()
  #expect(bytes[0] == bytes[0])
}
SWIFT

limited="$(grep -rl timeLimit Tests/CroptCoreTests | xargs -n 1 basename | sed 's/\.swift$//' | paste -sd '|' -)"

expect_report() {
  local sanitizer="$1" message="$2" log="$fixture/$1.log"
  echo "==> $sanitizer: the deliberate bug must be reported"
  # The run is expected to fail. The report in the log is what counts.
  scripts/test.sh --package-path "$fixture" --scratch-path "$fixture/.build-$sanitizer" \
    --sanitize="$sanitizer" --filter "BugTests.$sanitizer" >"$log" 2>&1 || true
  if ! grep -m 1 "$message" "$log"; then
    tail -20 "$log" >&2
    echo "error: the $sanitizer sanitizer did not report the bug" >&2
    exit 1
  fi
  echo "==> $sanitizer: Cropt's tests must pass"
  # A time limit also counts the wait behind the other tests, which a sanitizer makes long. So the
  # suites with a limit run apart from the rest.
  scripts/test.sh --scratch-path ".build/$sanitizer" --sanitize="$sanitizer" --skip "$limited"
  scripts/test.sh --scratch-path ".build/$sanitizer" --sanitize="$sanitizer" --filter "$limited"
}

expect_report thread "WARNING: ThreadSanitizer: data race"
expect_report address "ERROR: AddressSanitizer: heap-use-after-free"
echo "==> Both sanitizers work"
