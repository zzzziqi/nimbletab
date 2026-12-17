<div align="center">

<img src="assets/logo.png" width="112" alt="">

# NimbleTab

**Switch windows on your Mac, not just apps.**<br>
Every window with a live preview. Free, 2 MB, and your coding agent can install it for you.

[Download](https://github.com/zzzziqi/nimbletab/releases/latest/download/NimbleTab.dmg) · [Install with an agent](#install) · [Compared with AltTab](#compared-with-alttab) · [简体中文](README.zh-CN.md)

<img src="assets/demo.gif" width="820" alt="Holding Option and pressing Tab shows all windows with previews. The pointer minimizes one of them without leaving the panel.">

</div>

## Install

**Ask your agent.** Paste this into Claude Code, Codex, Cursor, or any agent with a terminal:

```text
Install NimbleTab on this Mac. Follow https://raw.githubusercontent.com/zzzziqi/nimbletab/main/AGENTS.md
```

It installs the app, checks it, and tells you which two switches to flip in System Settings. Only you can flip those.

**Or run one line:**

```bash
curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash
```

**Or download [NimbleTab.dmg](https://github.com/zzzziqi/nimbletab/releases/latest/download/NimbleTab.dmg)** and drag it into Applications. NimbleTab is not registered with Apple yet, so macOS stops it the first time. Open System Settings > Privacy & Security, scroll down, and click **Open Anyway**. The two ways above skip this step.

Then hold <kbd>⌥</kbd> and press <kbd>Tab</kbd>. To use <kbd>⌘</kbd> <kbd>Tab</kbd> instead, pick it in the menu bar.

## What you get

- **Every window, including the awkward ones**: minimized, hidden, full screen, on another desktop, and apps that have no window open.
- **No waiting.** The panel is there about 30 ms after the key press.
- **Tidy up while you are there.** Keep <kbd>⌥</kbd> held and press <kbd>W</kbd> to close, <kbd>M</kbd> to minimize, <kbd>H</kbd> to hide, <kbd>Q</kbd> to quit. Or use the buttons under the pointer. The panel stays open.
- **Idle until you need it.** No polling and no keyboard monitoring. macOS wakes it when you press the shortcut, and for a moment when an app starts or you change desktops.
- **Private.** There is no network code in it. No account, no telemetry, no update checks.

<img src="assets/buttons.jpg" width="820" alt="Four round buttons on the window under the pointer: quit, close, minimize and hide, with the name and key of the one being pointed at.">

## Compared with AltTab

[AltTab](https://alt-tab.app) is the window switcher most people know, and it does more than NimbleTab. This is where they differ.

| | NimbleTab | AltTab 11 |
|---|---|---|
| Price | Free, all of it | Free, Pro is $9.99 or $24.99 for life |
| License | MIT | GPL-3.0 |
| Key press to panel, as installed | **30 ms** | 125 ms, because it waits 100 ms on purpose |
| Key press to panel, AltTab's delay set to 0 | 30 ms | **24 ms** |
| Memory in use | **80 MB** | 163 MB |
| Setup by an agent | [AGENTS.md](AGENTS.md), status as JSON | Not documented |
| List and focus windows from a script | Yes | Yes |
| Search windows by typing | No | Pro |
| Icon-only and title-only styles | No | Pro |
| Themes, trackpad gestures, per-app rules | No | Yes |
| Opens with a double click after download | Not yet | Yes |
| Years of use on many Macs | No, it is new | Yes |

Measured on an M2 Pro with macOS 27.3. [How, and what it does not show](docs/benchmark.md).

**Pick AltTab** if you want search, gestures, or many options. **Pick NimbleTab** if you want the windows on screen at once and nothing to configure.

## For scripts and agents

```bash
alias nimbletab=/Applications/NimbleTab.app/Contents/Resources/nimbletab

nimbletab status         # {"ok":true,"ready":true,"trigger":"option","permissions":{…}}
nimbletab list           # every window: id, app, state, frame; add --titles for titles
nimbletab focus 4921     # bring exactly that window forward
nimbletab use command    # take over ⌘Tab; "use option" gives it back
```

`list` and `focus` run with your terminal's permissions, not NimbleTab's. Otherwise any program could read your window titles through it.

## Good to know

- Needs macOS 14 or later. Tested on macOS 27.3 with Apple silicon. It also starts on an Intel Mac with macOS 15, but switching there and on older versions [still needs someone to try it](https://github.com/zzzziqi/nimbletab/issues).
- **Accessibility** brings a window forward, **Screen Recording** shows titles and previews. It works without the second one, showing icons and app names only.
- Until NimbleTab is registered with Apple, macOS asks for both permissions again after an update.
- macOS has no public way to list, capture, or focus a single window on another desktop, so NimbleTab uses private system calls, as other switchers do. A macOS update can break one; then that feature switches off and the rest keeps working.

## Build it yourself

```bash
git clone https://github.com/zzzziqi/nimbletab && cd nimbletab && ./scripts/build.sh
```

Under 2,000 lines of Swift, no dependencies, no Xcode project. Apple's Command Line Tools are enough.

To remove NimbleTab with its settings and permissions: `curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash -s -- --uninstall`

## License

[MIT](LICENSE). NimbleTab is an independent project. It contains no AltTab code and is not affiliated with AltTab or Apple.
