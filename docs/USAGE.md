# My Profiles 使用手册

[项目首页](../README.md) · [English](README.en.md)

## 安装与更新

需要 macOS 14 或更新版本、Apple Command Line Tools 和 Google Chrome 或 Microsoft Edge。应用从 `~/Applications` 和 `/Applications` 查找浏览器。首次安装在仓库根目录运行 `Scripts/install.sh`。脚本会创建本机签名并打开应用。

更新时运行 `Scripts/build.sh`。在菜单栏面板点「彻底退出」，用 Finder 将 `.build/My Profiles.app` 替换到原位置。移动管理器后，可在卡片更多菜单中选择「更名或换图标」，点「保存」更新快捷方式。

## 从空白开始，或接管已有浏览器

<img align="right" src="editor.png" width="345" alt="新建浏览器时选择 Chrome 或 Edge、名称、角标和颜色">

按 **⌘N** 新建。每个环境有独立的浏览器数据目录，可以用名称、颜色和一到两个字符的角标来区分。空白环境不会继承登录状态、密码或历史。

首次打开只预览已有目录。在「接管已有浏览器」核对路径并勾选，确认后应用才会生成快捷方式、读取账户记录并自动刷新。原有启动器和数据目录会保留。

每个目录都使用其中的 `Default`。浏览器内部同一个根目录下的 `Profile 1`、`Profile 2` 等不会拆成独立环境。

<br clear="both">

## 账户与搜索

按 **⌘K** 搜索名称、域名、网站、邮箱或用户名。点「账户索引」查看记录对应的浏览器。点卡片标题查看完整列表。

管理器在启动、接管新环境、浏览器打开或退出时自动刷新。运行中的环境约每两分钟刷新一次。它不会为了刷新而启动浏览器、打开网页或向网站发送登录请求。

| 界面提示 | 如何理解 |
| --- | --- |
| Chrome 账户列表 | 本机 Chrome 资料中的 Google 邮箱，网页可能已退出 |
| 本机会话 | 发现与该站点有关的会话标记。邮箱或用户名来自同一站点的本地缓存，可能过时 |
| 身份待确认 | 有会话线索，但没有唯一、可识别的账户资料。打开网站核对 |
| 历史记录或标注 | 保留以便搜索。不会把旧邮箱自动绑定到新会话 |

目前尝试识别 Google、ChatGPT、Claude、Perplexity、GitHub、Notion、Figma、Slack、X、哔哩哔哩、知乎、小红书和抖音。网站可以随时更改存储格式，访客也可能有会话。**没有记录不代表未登录，有记录也不保证仍然可用。** 数据库锁定或系统限制读取时可能保留上次结果。

Google 记录支持「以此账户打开」Gmail、Gemini、Google 账户或云端硬盘。打开时所选邮箱会通过 `authuser` 参数发给 Google。请在网页中核对实际账户。抖音可在账户菜单中补充昵称和抖音号。

## 窗口、菜单栏和 Dock

- 在管理器里按 **⌘W**、**⌘Q** 或点红色关闭按钮会收起到菜单栏。菜单栏数字表示运行中的环境数。点一行切换，或点「显示管理器」。
- 按 **⌥⌘Q** 或在菜单栏点「彻底退出」结束管理器。已打开的浏览器继续运行。
- 在卡片更多菜单选择「在 Finder 中显示快捷方式」。只把 **MP · 名称.app** 拖入 Dock。更名后如旧入口失效，请重新固定。
- 默认使用原版浏览器，运行中的图标可能相同。「启动设置」中的独立运行图标是实验功能，冷启动时创建 APFS 副本并设置 Finder 图标。首次签名和执行检查可能需要一些时间。
- 不要直接打开或固定运行中的副本。裸副本缺少目录参数，可能打开主环境。如果副本失败，从更多菜单选择「用原版 Chrome 打开」或「用原版 Edge 打开」。请勿删除未知的 SingletonLock。

## 书签、偏好和扩展

接管同一浏览器的主环境后，创建时可以一次性导入 HTTP/HTTPS 书签、书签栏和主页按钮设置。书签 URL 本身可能含私密参数。

在已有环境详情的「浏览器扩展」旁选择从主环境导入，勾选项目并点「导入并打开商店」。在目标浏览器中逐项确认权限与安装。按扩展 ID 去重，回到详情后刷新安装状态。不会复制扩展设置或私有数据。商店已下架的扩展可能无法安装。

## 本机数据

- 管理信息位于 `~/Library/Application Support/My Profiles/profiles.sqlite`，未单独加密。请保护好本机账户，不要公开数据库或包含真实邮箱的截图。
- 新环境位于 `~/Library/Application Support/Chrome Profiles/` 或 `~/Library/Application Support/Edge Profiles/`。移除前先退出目标浏览器。移除会清理管理记录、快捷方式和托管副本，保留浏览器数据。重新接管不会恢复已删除的手动标注。
- 识别使用浏览器的 Preferences、Cookie 名称及有效期、站点本地存储。抖音还使用 Session Storage 和 IndexedDB。管理器不读取 Cookie 值或密码库。站点识别结果只在本机保存。
- 兼容早期安装的账户表可保留在被 Git 忽略的 `profiles/legacy.md`。仅在构建时有此文件且旧 Chrome 启动器参数匹配目录时导入。移动仓库后须重新构建。

## 构建与测试

```sh
Scripts/build.sh            # 本机构建和签名检查
Scripts/test.sh             # 临时数据、账户识别、路由和快捷方式，需安装 Chrome
Scripts/test.sh --browser   # 同开三个隔离 Chrome，短暂切换窗口
Scripts/test-ui.sh          # 虚构账户、菜单栏、快捷方式热启动和冷启动，需安装 Chrome
```

资源已包含在仓库中。只有重新生成浏览器和网站图标时才需要运行 `npm ci --ignore-scripts` 和 `npm run icons`。主图标使用 `Resources/AppIcon.png`，构建时会自动生成多尺寸 ICNS。
