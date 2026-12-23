# Phase 0 · macOS 浏览器身份验证

2026-12-21 在 macOS 27.2.1（arm64）、Chrome 159.0.8154.113 上测试。

**第三方案进展**　[保留 Google 签名并设置 Finder 图标](finder-icons.md) 的三个临时副本分别拥有自己的窗口和不同的运行时图标。正常退出并重启其中一个后仍保持区分。应用名和 Bundle ID 相同，尚未通过 Dock 和 ⌘Tab 实际验收。[修改 Bundle ID 并重新签名](CLONES.md) 的两种尝试都未能打开窗口。

## 前两种启动器方案

**结论**　可以按 Profile 独立启动、切换和退出 Chrome。两种启动方式都没能让浏览器窗口获得各自的应用名称和图标。管理器可以先按进程切换窗口，独立 Dock 和 ⌘Tab 体验仍需验证。

| 观测项 | Shell 启动器执行 Chrome | 常驻 Swift 启动器创建 Chrome 子进程 |
| --- | --- | --- |
| 启动器文件图标 | 3 个不同图标 | 3 个不同图标 |
| 启动器进程 | 执行 Chrome 后由 Chrome 接管 | 3 个独立普通应用，各有自己的图标、0 个窗口 |
| 浏览器进程 | 3 个，各有 1 个窗口 | 3 个，各有 1 个窗口 |
| 浏览器身份 | 均为 Google Chrome，标识符均为 `com.google.Chrome` | 同左 |
| 运行中浏览器图标 | 3 个相同 | 3 个相同 |
| 数据目录 | 各自创建 Default，目录锁指向对应主进程 | 同左 |
| 按进程激活 | 3 次都成功切到指定前台进程 | 同左 |
| 请求第二个浏览器正常退出 | 第二个退出，第一和第三个各保留 1 个窗口 | 同左 |

用 AppKit 读取运行应用和前台进程，用 Core Graphics 统计各进程屏幕上的普通窗口。图标统一渲染到 64 × 64 像素后取 SHA-256 的前 12 位。此次三个启动器分别为 `a00ffacf7a5c`、`d824d04812ac`、`8504b30b5a26`，浏览器均为 `c34b9dd689d7`。

## 复现

在仓库根目录运行。需要 Python 3.9+、Swift 编译器以及安装在用户或系统 Applications 目录的 Google Chrome。运行时会短暂打开三个空白窗口并依次切换前台。

```sh
python3 experiments/macos/probe.py
python3 experiments/macos/probe.py --wrapper
```

脚本为每个实例创建临时应用、独立的用户数据目录和随机 Bundle ID，使用同一个 Chrome 可执行文件。退出目标由本轮启动记录和临时目录参数共同确认，测试结束清理临时实例及文件。脚本不读取已有浏览器数据，不修改 Chrome 应用包。

## 验证边界

- 本次探针没有辅助功能或屏幕录制权限，直接读取 Dock 也超时。无法确认 Dock 上实际出现几个项目、点击目标和 ⌘Tab 的视觉呈现。上表的运行图标来自 `NSRunningApplication.icon`。
- 激活和退出使用 `NSRunningApplication.activate` / `terminate`，未模拟 Dock 点击和 ⌘Q。
- 只验证了数据目录及锁归属，没有使用真实账号测试登录态，也没有验证 Chrome 更新后的行为。
- 独立应用包的测试结果见上方链接。验收应同时检查实际 Dock 和 ⌘Tab 图标、窗口归属、重新激活与 ⌘Q 行为。
