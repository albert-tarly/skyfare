#!/usr/bin/env bash
# Text of a version's GitHub release: its part of CHANGELOG.md + how to start each build.
#   bash tools/release_notes.sh 0.8.0
set -euo pipefail
cd "$(dirname "$0")/.."
text=$(tr -d '\r' < CHANGELOG.md | awk -v v="$1" '/^## /{on=($2==v); next} on')
[ -n "$text" ] || { echo "no \"## $1\" in CHANGELOG.md" >&2; exit 1; }
cat <<END
$text

---

- Windows: run the .exe (SmartScreen: More info -> Run anyway; the exe isn't signed).
- Linux: unpack the .tar.gz, run Skyfare.sh.
- macOS (Intel and Apple Silicon): unzip, then right-click Skyfare.app -> Open the first time
  (not notarized; if macOS says it's damaged: xattr -cr Skyfare.app in Terminal).
END
