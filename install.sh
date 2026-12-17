#!/bin/bash
# Installs the latest NimbleTab release into /Applications. No sudo, nothing outside the app itself.
#   curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash
# Options: --uninstall   NIMBLETAB_DIR=<folder>   NIMBLETAB_VERSION=v0.1.0   NIMBLETAB_NO_OPEN=1
set -euo pipefail

main() {
  local dir="${NIMBLETAB_DIR:-/Applications}" repo="https://github.com/zzzziqi/nimbletab/releases" base tmp want got
  local app="$dir/NimbleTab.app" command="$dir/NimbleTab.app/Contents/Resources/nimbletab"
  die() { echo "nimbletab: $*" >&2; exit 1; }

  [ "$(uname -s)" = Darwin ] || die "this is a macOS app"
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "needs macOS 14 or later"

  if [ "${1:-}" = --uninstall ]; then
    [ -d "$app" ] || die "not installed in $dir"
    "$command" login off > /dev/null 2>&1 || true
    stop
    rm -rf "$app"
    defaults delete io.github.zzzziqi.nimbletab > /dev/null 2>&1 || true
    tccutil reset All io.github.zzzziqi.nimbletab > /dev/null 2>&1 || true
    echo "NimbleTab is removed, including its settings and permissions."
    return
  fi

  base="$repo/latest/download"; [ -z "${NIMBLETAB_VERSION:-}" ] || base="$repo/download/$NIMBLETAB_VERSION"
  tmp="$(mktemp -d)"; trap "rm -rf '$tmp'" EXIT
  echo "Downloading NimbleTab, about 1.5 MB. Nothing is changed until it has arrived and been checked."
  curl -fsSL --retry 3 "$base/NimbleTab.zip" -o "$tmp/NimbleTab.zip" || die "download failed: $base/NimbleTab.zip"
  curl -fsSL --retry 3 "$base/SHA256SUMS" -o "$tmp/SHA256SUMS" || die "download failed: $base/SHA256SUMS"
  want="$(awk '$2 == "NimbleTab.zip" {print $1}' "$tmp/SHA256SUMS")"; got="$(shasum -a 256 "$tmp/NimbleTab.zip" | cut -d' ' -f1)"
  [ -n "$want" ] && [ "$want" = "$got" ] || die "checksum does not match, nothing was installed"
  ditto -xk "$tmp/NimbleTab.zip" "$tmp/new"
  codesign --verify --strict "$tmp/new/NimbleTab.app" || die "the app is damaged, nothing was installed"
  # Versions before 0.1.2 carry no Developer ID, so they install only when asked for by number.
  [ -n "${NIMBLETAB_VERSION:-}" ] || codesign --verify -R='anchor apple generic and certificate leaf[subject.OU] = "C5GL6KSR3Z"' "$tmp/new/NimbleTab.app" 2> /dev/null || die "the app is not signed by the author, nothing was installed"

  mkdir -p "$dir"; [ -w "$dir" ] || die "cannot write to $dir; set NIMBLETAB_DIR=\$HOME/Applications"
  if [ -z "${NIMBLETAB_NO_OPEN:-}" ]; then stop; fi
  rm -rf "$app"; ditto "$tmp/new/NimbleTab.app" "$app"
  if [ -z "${NIMBLETAB_NO_OPEN:-}" ]; then open -g "$app"; fi
  echo "Installed $app ($(defaults read "$app/Contents/Info" CFBundleShortVersionString))"
  echo "Next: turn on NimbleTab in System Settings > Privacy & Security, under Accessibility and Screen Recording. Then hold ⌥ and press Tab."
  echo "Check: $command status"
}

stop() { pkill -TERM -x NimbleTab 2> /dev/null && sleep 1 || true; }   # asks it to quit, which hands ⌘Tab back to macOS

main "$@"
