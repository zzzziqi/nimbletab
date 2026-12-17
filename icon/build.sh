#!/bin/bash
# Recompiles the logo into icon/compiled. Needs full Xcode 26 or later; only necessary after changing the logo.
set -euo pipefail
cd "$(dirname "$0")"
python3 draw.py
mkdir -p compiled
xcrun actool NimbleTab.icon --compile compiled --app-icon NimbleTab --platform macosx --minimum-deployment-target 14.0 \
  --output-partial-info-plist "$(mktemp)" --errors --output-format human-readable-text > /dev/null
ls -l compiled
