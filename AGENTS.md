# NimbleTab for agents

You are probably here because someone asked you to install NimbleTab, a window switcher for macOS (hold ⌥, press Tab). Do the steps in order. Every `nimbletab` command prints one line of JSON with an `ok` field and exits with 1 when `ok` is false.

## Install

Requirements: macOS 14 or later. No sudo, no Homebrew, no Xcode.

1. Install. Read [install.sh](install.sh) first if you want to know what it does: it downloads the latest release from GitHub, checks its SHA-256, copies the app to `/Applications` and opens it.

   ```bash
   curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash
   ```

   If `/Applications` is not writable, run it as `curl … | NIMBLETAB_DIR="$HOME/Applications" bash`.

2. Check it.

   ```bash
   /Applications/NimbleTab.app/Contents/Resources/nimbletab status
   ```

   `"running":true` means it is installed and started. `permissions` will still be false.

3. Ask macOS for the two permissions. This opens System Settings at the right page.

   ```bash
   /Applications/NimbleTab.app/Contents/Resources/nimbletab permissions
   ```

   **Only the person at the Mac can allow them. Do not try to click the switches or edit the TCC database.** Tell them, in their language:
   - Accessibility: lets NimbleTab bring the chosen window to the front.
   - Screen Recording: lets it show window titles and previews. NimbleTab has no network code.
   - In System Settings > Privacy & Security, turn on NimbleTab under both.

4. When they say it is done, restart it, because macOS applies Screen Recording to newly started apps only. Then check again.

   ```bash
   /Applications/NimbleTab.app/Contents/Resources/nimbletab restart
   /Applications/NimbleTab.app/Contents/Resources/nimbletab status
   ```

   The installation is complete when `"ready":true`. Tell them: hold ⌥, press Tab, let go to switch.

## Ask before you change these

| What | Command |
|---|---|
| Use ⌘Tab instead of ⌥Tab. Replaces the macOS app switcher while NimbleTab runs. | `nimbletab use command` (back: `nimbletab use option`) |
| Start at login | `nimbletab login on` (or `off`) |
| Remove everything | `curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh \| bash -s -- --uninstall` |

If `otherSwitchersRunning` is not empty, another switcher such as AltTab may hold the same shortcut. Say so and let the person choose which one to keep. Do not quit or uninstall it yourself.

## Control windows

`nimbletab` below is `/Applications/NimbleTab.app/Contents/Resources/nimbletab`.

```bash
nimbletab list          # {"ok":true,"titlesReadable":true,"windows":[{"id":4921,"app":"Orbit","title":"…","state":"visible","frame":[0,38,1280,940],"pid":812}]}
nimbletab focus 4921    # brings exactly that window forward, also from another Space or the Dock
```

`state` is `visible`, `minimized`, `hidden` or `otherSpace`. `list` and `focus` use the permissions of the terminal they run in, never NimbleTab's, so titles are `null` unless that terminal may record the screen. Window titles are private: do not send them anywhere.

## Problems

| You see | Do |
|---|---|
| Permissions are on in System Settings but `status` says false | `nimbletab restart`. After an update: switch NimbleTab off and on again in both lists, since each unsigned build counts as a new app. |
| `"running":false` | `open -g /Applications/NimbleTab.app`, then `status` |
| "Apple could not verify" | Happens only with a browser download. The person opens System Settings > Privacy & Security and clicks Open Anyway, or you use install.sh. |
| ⌘Tab does nothing after a crash | `nimbletab restart`, then `nimbletab quit`. Quitting hands ⌘Tab back to macOS. |

## Build from source

Needs Apple's Command Line Tools only (`xcode-select --install`). There is no Xcode project and there are no dependencies.

```bash
git clone https://github.com/zzzziqi/nimbletab && cd nimbletab
./scripts/build.sh           # build/NimbleTab.app, universal
./scripts/dev-install.sh     # build and replace the copy in /Applications
```

## Change the code

- `Sources/Windows.swift` finds windows and focuses them. `Sources/Switcher.swift` is the state machine. `Sources/Panel.swift` and `Sources/TileButtons.swift` draw. `Sources/System.swift` holds every private macOS call, each looked up at run time so a missing one switches off a feature instead of crashing.
- Keep it idle between uses: no timers, polling or event taps while the panel is closed.
- Keep it small: no dependencies, no network code, no telemetry.
- `Sources/Commands.swift` must never return window titles or pictures obtained with NimbleTab's own permissions.
- Test with `./scripts/build.sh --dev`, which compiles in `Sources/SelfTest.swift`. It moves the real pointer and presses real keys, so ask before running it on someone's Mac.
