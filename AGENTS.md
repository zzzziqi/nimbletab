# NimbleTab for agents

You are probably here because someone asked you to install NimbleTab, a window switcher for macOS (hold ⌥, press Tab). Do the steps in order.

Before you start, know this and tell the person if they ask:

- It is open source (MIT), signed with the Developer ID of Guangzhou Jiaoyue Technology Co., Limited (team `C5GL6KSR3Z`, the author's company) and notarized by Apple. The installer refuses anything signed by someone else. Notarized means Apple scanned it for malware, not that Apple reviewed it.
- It will ask for two powerful permissions, Accessibility and Screen Recording. The source has no network code; `grep -rn "URLSession\|NWConnection\|socket(" Sources` finds nothing.

## Install

Requirements: macOS 14 or later. No sudo, no Homebrew, no Xcode.

1. **Is it already there?** If `/Applications/NimbleTab.app` exists, the installer quits it and replaces it with the latest version. Settings and permissions stay, except when updating from 0.1.0 or 0.1.1, which were not signed: then the person allows both permissions once more. Ask before updating.

2. **Install.** [install.sh](install.sh) downloads the latest release (about 1.5 MB), checks its SHA-256 and signature, quits a running NimbleTab, replaces `/Applications/NimbleTab.app` and opens it. Nothing changes until the download is complete and checked, so it is safe to run again. On a slow connection it can take a few minutes; allow a long timeout.

   ```bash
   curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash
   ```

   If `/Applications` is not writable, install for this user only:

   ```bash
   export NIMBLETAB_DIR="$HOME/Applications"
   curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash
   ```

3. **Set a shortcut for the commands below.** Use the folder from step 2 if you changed it.

   ```bash
   nimbletab="/Applications/NimbleTab.app/Contents/Resources/nimbletab"
   "$nimbletab" status
   ```

   Expect `"running":true`. If it is false, run `open -g /Applications/NimbleTab.app` and check again. Both `permissions` are still false.

4. **Ask macOS for the permissions.**

   ```bash
   "$nimbletab" permissions
   ```

   This adds NimbleTab to both lists and opens System Settings at the first one that is missing. **Only the person at the Mac can allow them. Do not click the switches for them and do not edit the TCC database.** Tell them, in their language, to open System Settings > Privacy & Security and turn on NimbleTab under:
   - **Accessibility**, so it can bring the chosen window to the front
   - **Screen Recording** (also called Screen & System Audio Recording), so it can show window titles and previews

   If NimbleTab is missing from a list, they can add it there with the + button.

5. **When they say it is done, restart and check.** macOS applies Screen Recording to newly started apps only.

   ```bash
   "$nimbletab" restart
   "$nimbletab" status
   ```

   The installation is complete when `"ready":true`. Tell them: hold ⌥, press Tab, let go to switch.

## Commands

Each prints one line of JSON on stdout with `ok`, and exits with 1 when `ok` is false.

| Command | What it does |
|---|---|
| `status` | Reads `version`, `path`, `running`, `trigger` (`option` or `command`), `opensAtLogin`, `permissions`, `ready` (running and both permissions allowed) and `otherSwitchersRunning`. Starts a second, invisible copy for a moment to ask macOS. |
| `permissions` | See step 4. |
| `restart`, `quit` | Every running copy of NimbleTab. Quitting hands ⌘Tab back to macOS. |
| `use command` | **Ask first.** Takes over ⌘Tab, replacing the macOS app switcher while NimbleTab runs. `use option` goes back. |
| `login on` | **Ask first.** Starts it at login. `login off` stops that. |
| `list` | Open windows: `id`, `app`, `pid`, `state` (`visible`, `minimized`, `hidden`, `otherSpace`), `frame`. No titles. |
| `list --titles` | The same with window titles. **Titles are private**: mail subjects, document names, chats. If you run on a remote model, reading them sends them there. Use it only when the task needs titles. |
| `focus <id>` | Brings exactly that window forward, also from another desktop or the Dock. |

`list` and `focus` use the permissions of the terminal they run in, never NimbleTab's. Without Screen Recording for that terminal, titles are `null`.

If `otherSwitchersRunning` is not empty, another switcher such as AltTab may hold the same shortcut. Say so and let the person choose. Do not quit or uninstall it yourself.

## Uninstall

Ask first. This removes the app, its settings and its permissions. Set `NIMBLETAB_DIR` again if you used it.

```bash
curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash -s -- --uninstall
```

## Problems

| You see | Do |
|---|---|
| Allowed in System Settings, but `status` says false | `restart`. After updating from 0.1.0 or 0.1.1, the person switches NimbleTab off and on again in both lists, because those versions were not signed. |
| "Apple could not verify" | That copy is 0.1.0 or 0.1.1, or it was changed. Install the latest version. |
| ⌘Tab does nothing after a crash | `restart`, then `quit`. NimbleTab is then closed and the macOS switcher works again. |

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
