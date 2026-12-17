#!/bin/bash
# Builds and replaces /Applications/NimbleTab.app with this checkout. Pass --dev to include the self-test.
# Optional, untracked local.env: NIMBLETAB_SIGN and NIMBLETAB_BUNDLE_ID. With a stable certificate macOS keeps the
# granted permissions from build to build; ad hoc builds have to be allowed again each time.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f local.env ]; then set -a; . ./local.env; set +a; fi
./scripts/build.sh "$@"
pkill -TERM -x NimbleTab || true
sleep 1
rm -rf /Applications/NimbleTab.app
ditto build/NimbleTab.app /Applications/NimbleTab.app
open -g /Applications/NimbleTab.app
