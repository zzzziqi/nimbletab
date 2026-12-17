#!/bin/bash
# Builds build/NimbleTab.app. Needs only Apple's Command Line Tools (xcode-select --install).
#   --dev        this Mac's architecture only, with the self-test compiled in
#   NIMBLETAB_SIGN="Developer ID Application: …"   sign with a certificate instead of ad hoc
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(cat VERSION)"
app=build/NimbleTab.app
id="${NIMBLETAB_BUNDLE_ID:-io.github.zzzziqi.nimbletab}"
flags=(-O -whole-module-optimization -swift-version 5)
archs=(arm64 x86_64)
if [ "${1:-}" = --dev ]; then flags+=(-D SELFTEST); archs=("$(uname -m)"); fi

rm -rf "$app" build/arch; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/arch
for a in "${archs[@]}"; do swiftc "${flags[@]}" -target "$a-apple-macos14.0" Sources/*.swift -o "build/arch/$a"; done
lipo -create $(printf 'build/arch/%s ' "${archs[@]}") -output "$app/Contents/MacOS/NimbleTab"
strip -x "$app/Contents/MacOS/NimbleTab"
cp icon/compiled/* "$app/Contents/Resources/"
install -m 755 scripts/nimbletab "$app/Contents/Resources/nimbletab"
cp LICENSE "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleName</key><string>NimbleTab</string>
<key>CFBundleExecutable</key><string>NimbleTab</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>CFBundleIconFile</key><string>NimbleTab</string>
<key>CFBundleIconName</key><string>NimbleTab</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict></plist>
P
if [ -n "${NIMBLETAB_SIGN:-}" ]; then
  stamp=(--timestamp); case "$NIMBLETAB_SIGN" in "Developer ID"*) ;; *) stamp=(--timestamp=none) ;; esac
  codesign --force --options runtime "${stamp[@]}" --sign "$NIMBLETAB_SIGN" "$app"
else
  codesign --force --options runtime --sign - "$app"
fi
codesign --verify --strict "$app"
echo "built $app $version ($(lipo -archs "$app/Contents/MacOS/NimbleTab"), $(du -sh "$app" | cut -f1 | tr -d ' '))"
