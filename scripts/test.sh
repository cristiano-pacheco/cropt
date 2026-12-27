#!/bin/bash
# Runs the tests. Extra arguments go to `swift test`, for example:
#   scripts/test.sh --sanitize=thread
#   scripts/test.sh --enable-code-coverage
set -euo pipefail
cd "$(dirname "$0")/.."

# Xcode finds the Testing framework by itself. The Command Line Tools need its path.
developer_dir="${DEVELOPER_DIR:-$(xcode-select -p)}"
frameworks="$developer_dir/Library/Developer/Frameworks"
libraries="$developer_dir/Library/Developer/usr/lib"
flags=()
if [[ -d "$frameworks/Testing.framework" ]]; then
  flags=(
    -Xswiftc -F -Xswiftc "$frameworks"
    -Xlinker -F -Xlinker "$frameworks"
    -Xlinker -rpath -Xlinker "$frameworks"
    -Xlinker -rpath -Xlinker "$libraries"
  )
fi

# macOS ships bash 3.2, which rejects an empty array under `set -u`.
exec swift test ${flags[@]+"${flags[@]}"} "$@"
