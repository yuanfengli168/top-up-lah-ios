#!/usr/bin/env bash
#
# bin/generate.sh — regenerate the Xcode project, then open it in Xcode.
#
# Requires:
#   • macOS with Xcode 16+
#   • xcodegen installed (https://github.com/yonaskolb/XcodeGen)
#       brew install xcodegen
#
# Usage:
#   bin/generate.sh           # generate + open
#   bin/generate.sh --no-open # generate only
#

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "❌ xcodegen not found. Install it with:  brew install xcodegen" >&2
  exit 1
fi

echo "▶︎ Generating TopUpLah.xcodeproj from project.yml …"
xcodegen generate

if [ "${1:-}" != "--no-open" ]; then
  echo "▶︎ Opening in Xcode …"
  open TopUpLah.xcodeproj
  echo "✅ Done. Press ⌘R in Xcode to build & run."
else
  echo "✅ Done. Open with:  open TopUpLah.xcodeproj"
fi
