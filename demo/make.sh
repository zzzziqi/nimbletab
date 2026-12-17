#!/bin/bash
# Builds the made-up demo apps into a new temporary folder and prints its path.
set -euo pipefail
cd "$(dirname "$0")"
out="$(mktemp -d)"
swiftc -O host.swift -o "$out/host"
for name in Codebase Orbit Shellfish Papermill Tempo Ledger Pigeon; do
  contents="$out/$name.app/Contents"
  mkdir -p "$contents/MacOS" "$contents/Resources" "$out/$name.iconset"
  cp "$out/host" "$contents/MacOS/$name"
  "$out/host" icon "$name" "$out/$name.iconset"
  iconutil -c icns "$out/$name.iconset" -o "$contents/Resources/icon.icns"
  cat > "$contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>demo.nimbletab.$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
done
echo "$out"
