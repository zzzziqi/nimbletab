#!/bin/bash
# Publishes the version in VERSION: builds here, signs with the Developer ID in this Mac's keychain, has Apple
# notarize it, checks the result the way a stranger's Mac would, then creates the tag and the GitHub release.
# The certificate never leaves this Mac, so GitHub only builds and tests.  --check stops before anything is public.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=zzzziqi/nimbletab; tag="v$(cat VERSION)"; notes="docs/releases/$(cat VERSION).md"
die() { echo "publish: $*" >&2; exit 1; }
[ -f release.env ] || die "release.env is missing (NIMBLETAB_SIGN, NIMBLETAB_NOTARY)"
set -a; . ./release.env; set +a; unset NIMBLETAB_BUNDLE_ID
[ -f "$notes" ] || die "write $notes first"
[ -z "$(git status --porcelain)" ] || die "commit your changes first"
security find-identity -v -p codesigning | grep -qF "$NIMBLETAB_SIGN" || die "no such certificate in the keychain: $NIMBLETAB_SIGN"
./scripts/release.sh

test="$(mktemp -d)"; ditto -xk dist/NimbleTab.zip "$test"
for app in build/NimbleTab.app "$test/NimbleTab.app"; do
  spctl --assess --type execute "$app" || die "macOS would block $app"
  xcrun stapler validate -q "$app" || die "no notarization ticket in $app"
done
spctl --assess --type open --context context:primary-signature dist/NimbleTab.dmg || die "macOS would block the dmg"
if strings -a build/NimbleTab.app/Contents/MacOS/NimbleTab | grep -qE '/Users/|--selftest'; then die "the app contains local paths or test code"; fi
echo "ready: $tag"; [ "${1:-}" != --check ] || exit 0

git tag "$tag"; git push -q origin "$tag"
gh release create "$tag" dist/NimbleTab.dmg dist/NimbleTab.zip dist/SHA256SUMS -R "$repo" --verify-tag --title "NimbleTab ${tag#v}" --notes-file "$notes"
