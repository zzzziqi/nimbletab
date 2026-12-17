#!/bin/bash
# Makes dist/NimbleTab.dmg, dist/NimbleTab.zip and dist/SHA256SUMS.
# With NIMBLETAB_SIGN (a Developer ID certificate) and NIMBLETAB_NOTARY (a notarytool keychain profile) both are
# notarized and open with a double click. Without them the app is signed ad hoc and macOS asks for confirmation once.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
app=build/NimbleTab.app
rm -rf dist build/dmg; mkdir -p dist build/dmg
notarize() { xcrun notarytool submit "$1" --keychain-profile "$NIMBLETAB_NOTARY" --wait; }
if [ -n "${NIMBLETAB_NOTARY:-}" ]; then
  ditto -ck --norsrc --noextattr --keepParent "$app" build/notarize.zip; notarize build/notarize.zip; xcrun stapler staple "$app"
fi
ditto -ck --norsrc --noextattr --keepParent "$app" dist/NimbleTab.zip
ditto "$app" build/dmg/NimbleTab.app
ln -s /Applications build/dmg/Applications
[ -n "${NIMBLETAB_NOTARY:-}" ] || cp scripts/dmg-note.txt "build/dmg/Blocked by macOS？ 打不开看这里.txt"
hdiutil create -quiet -volname NimbleTab -srcfolder build/dmg -fs HFS+ -format UDZO -ov dist/NimbleTab.dmg
if [ -n "${NIMBLETAB_NOTARY:-}" ]; then
  codesign --timestamp --sign "$NIMBLETAB_SIGN" dist/NimbleTab.dmg; notarize dist/NimbleTab.dmg; xcrun stapler staple dist/NimbleTab.dmg
fi
(cd dist && shasum -a 256 NimbleTab.dmg NimbleTab.zip > SHA256SUMS && cat SHA256SUMS && ls -lh)
