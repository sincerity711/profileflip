<p align="center">
  <img src="Resources/AppIcon.png" width="110" alt="ProfileFlip">
</p>

<h1 align="center">ProfileFlip</h1>

<p align="center">
  <strong>按邮箱找窗口，从 Mac 菜单栏切换 Chrome 和 Edge 环境。</strong><br>
  Find a window by email and switch Chrome or Edge profiles from the Mac menu bar.
</p>

<p align="center">
  <a href="#简体中文"><strong>简体中文</strong></a> ·
  <a href="#english"><strong>English</strong></a><br>
  <sub>macOS 14+ · SwiftUI + AppKit · 0.6.0 Preview</sub>
</p>

## 简体中文

[快速开始](#快速开始) · [账户与隐私](#账户与隐私) · [开发与验证](#开发与验证) · [使用手册](docs/USAGE.md)

忘了工作邮箱登录在哪个窗口？按 **⌘K**，输入邮箱、用户名或网站。选中匹配的环境，就能切到已打开的窗口，或用它自己的数据目录启动浏览器。

![My Profiles 中文界面，展示四个 Chrome 和 Edge 环境及虚构账户](docs/preview.png)

| 想做什么 | 怎么做 |
| --- | --- |
| 分开工作和个人账户 | 按 **⌘N**，选择浏览器、颜色和角标。创建时可以从同一浏览器的主环境导入书签和部分偏好。 |
| 继续使用已有环境 | 点「接管已有浏览器」，核对路径并勾选。原有目录和启动器会保留。 |
| 查找某个账户 | 打开「账户索引」查看匹配的环境。首页卡片最多显示三个账户，点标题查看全部。 |
| 从菜单栏或 Dock 切换 | 按 **⌘W** 或 **⌘Q** 收起主窗口。点菜单栏图标切换，或把 `~/Applications` 里的 **MP · 名称.app** 拖到 Dock。按 **⌥⌘Q** 彻底退出管理器。 |

### 快速开始

准备好 macOS 14 或更新版本、Apple Command Line Tools，以及 Google Chrome 或 Microsoft Edge。

```sh
git clone https://github.com/sincerity711/profileflip.git
cd profileflip
Scripts/install.sh
```

ProfileFlip 在 Mac 上显示为 **My Profiles**。脚本会在本机编译、签名并打开 `~/Applications/My Profiles.app`。如果已有安装，脚本会保留旧版，把新版本放在 `.build/`。日常使用无需 Node.js、第三方 Swift 包或服务器。

- **选择语言**　默认跟随 macOS。按 **⌘,** 打开「设置」→「语言」，选择「跟随系统」、English 或简体中文。切换立即生效，应用会记住你的选择。
- **选择环境**　首次启动只预览可接管的目录。每个环境使用独立用户数据目录中的 `Default`。同一目录里的 `Profile 1`、`Profile 2` 等不会拆成独立环境。

### 账户与隐私

只对你接管或新建的环境自动刷新。支持 Google、ChatGPT、Claude、Perplexity、GitHub、Notion、Figma、Slack、X、哔哩哔哩、知乎、小红书和抖音。

- **如何识别**　管理器直接读取浏览器账户资料、站点缓存和 Cookie 元数据，不读取密码库或 Cookie 值。只有会话线索时显示「身份待确认」。本地记录可能过期，请在网站上核对实际登录账户。
- **保存什么**　账户和扩展清单只保留在内存中，每次刷新都会替换上次结果。SQLite 只保存环境和启动配置。移除环境会清理管理记录、快捷方式和托管副本，保留浏览器数据。主环境受保护。
- **何时联网**　自动刷新不会访问网站。主动选择 Google 账户打开 Gmail 等服务时，浏览器会通过 `authuser` 参数把所选邮箱发给 Google。

> [!IMPORTANT]
> 独立运行图标仍是实验功能。Dock 只固定 **MP ·** 快捷方式。直接打开浏览器副本可能进入主环境。

### 开发与验证

```sh
Scripts/build.sh    # 构建并签名 .build/My Profiles.app
Scripts/test.sh     # 用临时数据验证中英文文案、账户识别、存储和快捷方式
Scripts/test-ui.sh  # 用虚构账户验证语言切换、窗口、菜单栏和 Chrome 快捷方式
```

[使用与更新](docs/USAGE.md) · [图标来源](Resources/Logos/CREDITS.txt) · [English ↓](#english)

---

## English

[Quick start](#quick-start) · [Accounts and privacy](#accounts-and-privacy) · [Build and test](#build-and-test) · [User guide](docs/README.en.md)

Which window has your work email open? Press **⌘K** and search by email, username, or website. Choose a matching profile to bring its window forward or launch the browser with that profile’s own data directory.

![My Profiles in English with four Chrome and Edge profiles and fictional accounts](docs/preview-en.png)

| To do this | How |
| --- | --- |
| Separate work and personal accounts | Press **⌘N** and choose a browser, color, and badge. You can import bookmarks and selected preferences from the same browser’s main profile during setup. |
| Keep using an existing profile | Choose **Add Existing Profiles**, check the paths, and select the profiles you want. Your original folders and launchers stay in place. |
| Find an account | Open **Account Index** to see matching profiles. Each card previews up to three accounts. Click its title to see them all. |
| Switch from the menu bar or Dock | Press **⌘W** or **⌘Q** to hide the window. Click the menu bar icon to switch, or drag **MP · Name.app** from `~/Applications` to the Dock. Press **⌥⌘Q** to quit the manager. |

### Quick start

You’ll need macOS 14 or later, Apple Command Line Tools, and Google Chrome or Microsoft Edge.

```sh
git clone https://github.com/sincerity711/profileflip.git
cd profileflip
Scripts/install.sh
```

ProfileFlip appears on your Mac as **My Profiles**. The script builds and signs the app locally, then opens `~/Applications/My Profiles.app`. If you already have a copy installed, the script keeps it and leaves the new build in `.build/`. The app runs without Node.js, third-party Swift packages, or a server.

- **Choose a language.** The interface follows macOS by default. Press **⌘,** and go to **Settings → Language**. Choose **System Default**, **English**, or **简体中文**. The change takes effect immediately and the app remembers your choice.
- **Choose your profiles.** On first launch, you can preview available directories before adding any. Each profile uses `Default` in a separate browser data directory. Profiles such as `Profile 1` and `Profile 2` inside the same directory are not imported separately.

### Accounts and privacy

Automatic refresh runs only for profiles you add or create. Supported services include Google, ChatGPT, Claude, Perplexity, GitHub, Notion, Figma, Slack, X, Bilibili, Zhihu, RedNote, and Douyin.

- **How detection works.** My Profiles reads browser account information, site caches, and cookie metadata. It skips passwords and cookie values. **Identity unknown** means a session may exist but the account could not be identified. Local records can be stale, so confirm the account on the website.
- **What stays on disk.** Account results and extension lists live in memory. Each refresh replaces the previous results. SQLite stores only profile and launch settings. Removing a profile clears its management record, shortcut, and managed browser copy while keeping its browser data. The main profile is protected.
- **When the browser connects.** Automatic refresh runs locally without contacting websites. When you choose a Google account to open Gmail or another Google service, the browser sends the selected email to Google in the `authuser` parameter.

> [!IMPORTANT]
> Separate icons for running browsers are experimental. Pin only **MP ·** shortcuts to the Dock. Opening a browser copy directly may launch your main profile.

### Build and test

```sh
Scripts/build.sh    # Build and sign .build/My Profiles.app
Scripts/test.sh     # Check both languages, account detection, storage, and shortcuts with temporary data
Scripts/test-ui.sh  # Test language switching, windows, the menu bar, and Chrome shortcuts with fictional accounts
```

[Usage and updates](docs/README.en.md) · [Icon credits](Resources/Logos/CREDITS.txt) · [简体中文 ↑](#简体中文)
