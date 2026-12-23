<p align="center">
  <img src="Resources/AppIcon.png" width="114" alt="My Profiles">
</p>

<h1 align="center">My Profiles</h1>

<p align="center">
  <strong>在 Mac 上，一眼认出每个 Chrome 和 Edge 窗口里的身份。</strong><br>
  <sub>A native macOS profile switcher for Chrome and Edge · SwiftUI + AppKit · macOS 14+</sub>
</p>

<p align="center">
  <a href="#快速开始">快速开始</a>　·　<a href="docs/USAGE.md">使用手册</a>　·　<a href="#账户与隐私">账户与隐私</a>　·　<a href="docs/README.en.md">English</a>
</p>

![My Profiles 深色模式下的 Chrome 和 Edge 工作区，使用虚构账户](docs/preview.png)

忘了哪个浏览器里登录着工作邮箱？按 **⌘K**，搜邮箱、网站或用户名，找到对应的 Profile。已经打开的窗口会切到前台，关闭的环境会用自己的数据目录启动。

| 想做什么 | 怎么做 |
| --- | --- |
| 同时使用工作和个人账户 | 按 **⌘N** 新建环境，选浏览器、颜色和角标。书签和部分偏好可从同一浏览器的主环境一次性导入。 |
| 接着用原来的环境 | 点「接管已有浏览器」，核对路径并勾选。原有目录和启动器保留。 |
| 找到登录过某个网站的窗口 | 在「账户索引」查看本机记录。常用网站的会话提示会在后台刷新。 |
| 清理历史账户 | 点卡片底部的「历史」，逐条删除本机记录。不会退出网站或清除 Cookie。 |
| 关掉管理器窗口后继续切换 | 点菜单栏图标，或把 `~/Applications` 里的 **MP · 名称.app** 拖到 Dock。 |

## 快速开始

当前为 **0.4.1 预览版**，界面为简体中文。准备好 macOS 14 或更新版本、Apple Command Line Tools，以及 Google Chrome 或 Microsoft Edge。

```sh
git clone https://github.com/sincerity711/my-profiles.git
cd my-profiles
Scripts/install.sh
```

脚本会在本机编译、签名并打开 `~/Applications/My Profiles.app`。已有安装会保留。只想构建时运行 `Scripts/build.sh`。日常使用无需 Node.js、第三方 Swift 包或服务器。

> [!TIP]
> 首次启动只预览可接管的目录。你也可以从空白环境开始。每个环境使用独立用户数据目录里的 `Default`，同一目录下的 Chrome 或 Edge 内置个人资料不会被逐个导入。

## 账户与隐私

- **自动刷新**覆盖 Google、ChatGPT、Claude、Perplexity、GitHub、Notion、Figma、Slack、X、哔哩哔哩、知乎、小红书和抖音。仅处理已接管或新建的环境。
- **身份有时无法确定。** 本地会话标记可能过期，网站也可能改变存储方式。能从缓存识别时显示邮箱或昵称，只有会话线索时显示「身份待确认」。以网页实际显示为准。
- **数据留在本机。** 管理器读取浏览器本地的账户资料、站点缓存及 Cookie 元数据。它不读取密码库或 Cookie 值。账户索引保存在本机 SQLite 中，未单独加密。主动打开网站时由浏览器联网，[了解数据范围和 Google 跳转参数](docs/USAGE.md)。
- **移除保留浏览器数据**，清理的是管理记录、快捷方式和托管副本。主环境受保护。

> [!IMPORTANT]
> 独立运行图标仍是实验功能。Dock 只固定 **MP ·** 快捷方式。直接打开浏览器副本可能进入主环境。

## 开发与验证

```sh
Scripts/build.sh    # 生成 .build/My Profiles.app
Scripts/test.sh     # 用临时目录验证存储、账户识别、快捷方式和启动保护
Scripts/test-ui.sh  # 用虚构账户验证窗口、菜单栏和 Chrome 快捷方式
```

[使用与更新](docs/USAGE.md) · [架构决策](docs/ADR.md) · [初版产品设计](docs/PDR.md) · [macOS 实验](experiments/macos/README.md) · [图标来源](Resources/Logos/CREDITS.txt)
