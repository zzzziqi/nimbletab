<div align="center">

<img src="assets/logo.png" width="112" alt="">

# NimbleTab

**在 Mac 上切换窗口，而不只是切换应用。**<br>
每个窗口都有预览图。免费，2 MB，让你的 AI agent 帮你装好。

[下载](https://github.com/zzzziqi/nimbletab/releases/latest/download/NimbleTab.dmg) · [让 agent 安装](#安装) · [和 AltTab 对比](#和-alttab-对比) · [English](README.md)

<img src="assets/demo.gif" width="820" alt="按住 Option 再按 Tab，显示所有窗口和预览图。鼠标直接在面板里最小化了一个窗口。">

</div>

## 安装

**交给 agent。** 把这句话发给 Claude Code、Codex、Cursor，或者任何能用终端的 agent：

```text
帮我在这台 Mac 上安装 NimbleTab，按照 https://raw.githubusercontent.com/zzzziqi/nimbletab/main/AGENTS.md 来做
```

它会装好、检查好，再告诉你要在“系统设置”里打开哪两个开关。这两个开关只能你自己点。

**或者运行一行命令：**

```bash
curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash
```

**或者下载 [NimbleTab.dmg](https://github.com/zzzziqi/nimbletab/releases/latest/download/NimbleTab.dmg)**，拖进“应用程序”。NimbleTab 还没有向苹果登记，所以第一次打开会被系统拦下。打开“系统设置 > 隐私与安全性”，往下滚，点**仍要打开**。用上面两种方式安装不需要这一步。

装好后按住 <kbd>⌥</kbd> 再按 <kbd>Tab</kbd>。想换成 <kbd>⌘</kbd> <kbd>Tab</kbd>，在菜单栏里选。

## 它能做什么

- **所有窗口都在，包括麻烦的那些**：最小化的、隐藏的、全屏的、在别的桌面上的，还有没开窗口的应用。
- **不用等。** 按下按键约 30 毫秒，面板就出来了。
- **顺手整理窗口。** 按住 <kbd>⌥</kbd> 不放，按 <kbd>W</kbd> 关闭、<kbd>M</kbd> 最小化、<kbd>H</kbd> 隐藏、<kbd>Q</kbd> 退出，也可以点鼠标下的按钮。面板不会关。
- **不用的时候就闲着。** 不轮询，不监听键盘。你按快捷键时系统才叫醒它，另外在启动新应用或切换桌面时会醒一下。
- **不联网。** 里面没有任何联网代码。不用注册，不收集数据，不检查更新。

<img src="assets/buttons.jpg" width="820" alt="鼠标所在的窗口上有四个圆形按钮：退出、关闭、最小化、隐藏，并显示当前按钮的名称和按键。">

## 和 AltTab 对比

[AltTab](https://alt-tab.app) 是大家最熟悉的窗口切换器，功能也比 NimbleTab 多。两者的区别在这里：

| | NimbleTab | AltTab 11 |
|---|---|---|
| 价格 | 全部免费 | 基础版免费，Pro 9.99 美元，终身版 24.99 美元 |
| 许可证 | MIT | GPL-3.0 |
| 按键到面板出现，默认设置 | **30 毫秒** | 125 毫秒，因为它故意等 100 毫秒 |
| 按键到面板出现，AltTab 延迟设为 0 | 30 毫秒 | **24 毫秒** |
| 占用内存 | **80 MB** | 163 MB |
| 让 agent 安装 | [AGENTS.md](AGENTS.md)，用 JSON 返回状态 | 没有文档 |
| 用脚本列出和切换窗口 | 可以 | 可以 |
| 打字搜索窗口 | 没有 | Pro |
| 只显示图标或标题的样式 | 没有 | Pro |
| 主题、触控板手势、按应用设置规则 | 没有 | 有 |
| 下载后双击就能打开 | 还不行 | 可以 |
| 在大量 Mac 上用了多年 | 没有，它是新的 | 是 |

在 M2 Pro、macOS 27.3 上测的。[怎么测的，以及这些数字说明不了什么](docs/benchmark.md)（英文）。

**选 AltTab**：你需要搜索、手势或很多自定义选项。**选 NimbleTab**：你想要窗口立刻出现，不想折腾设置。

## 给脚本和 agent 用

```bash
alias nimbletab=/Applications/NimbleTab.app/Contents/Resources/nimbletab

nimbletab status         # {"ok":true,"ready":true,"trigger":"option","permissions":{…}}
nimbletab list           # 所有窗口：编号、应用、状态、位置；加 --titles 才有标题
nimbletab focus 4921     # 把这个窗口调到最前面
nimbletab use command    # 接管 ⌘Tab；use option 还回去
```

`list` 和 `focus` 用的是你终端的权限，不是 NimbleTab 的。否则任何程序都能借它读你的窗口标题。

## 你需要知道的

- 需要 macOS 14 或更新版本。目前只在 macOS 27.3、Apple 芯片上测过。在 Intel、macOS 15 上能启动，但那上面和旧系统上的切换[还需要有人试一下](https://github.com/zzzziqi/nimbletab/issues)。
- **辅助功能**用来把窗口调到最前面，**屏幕录制**用来显示标题和预览图。不给第二个也能用，只是只显示图标和应用名。
- 在向苹果登记之前，每次更新后系统都会重新问你要这两个权限。
- macOS 没有公开的方法去列出、截取或切换别的桌面上的单个窗口，所以 NimbleTab 和其他切换器一样，用了系统的私有接口。系统更新可能弄坏其中一个，那时对应功能会关掉，其他功能照常。

## 自己编译

```bash
git clone https://github.com/zzzziqi/nimbletab && cd nimbletab && ./scripts/build.sh
```

不到 2000 行 Swift，没有依赖，没有 Xcode 工程，装了苹果的命令行工具就能编译。

卸载，并清掉设置和权限：`curl -fsSL https://raw.githubusercontent.com/zzzziqi/nimbletab/main/install.sh | bash -s -- --uninstall`

## 许可证

[MIT](LICENSE)。NimbleTab 是独立项目，不包含 AltTab 的代码，和 AltTab、苹果都没有关系。
