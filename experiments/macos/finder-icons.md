# APFS 副本与 Finder 自定义图标

在 macOS 27.2.1、Google Chrome 159.0.8154.113 上，保留原始 Chrome 可执行文件、Info.plist 和签名。每个临时副本使用独立文件名，通过 NSWorkspace.setIcon 设置不同的系统示例图标。只从管理脚本显式传入临时数据目录启动。

## 观测结果

| 临时副本 | 初次启动图标指纹 | 第二个副本重启后 | 普通窗口数 |
| --- | --- | --- | --- |
| Finder Test 1 | `4a914ce56e8a` | `4a914ce56e8a` | 1 |
| Finder Test 2 | `79acded7eaaf` | `79acded7eaaf` | 1 |
| Finder Test 3 | `5858805e9021` | `5858805e9021` | 1 |

三者的应用文件图标和对应运行进程图标逐一匹配，各自的数据目录锁均属于相应进程。按进程分别激活时，三者都能进入前台。请求第二个正常退出后，第一、第三个保留原进程和窗口。用相同的应用路径及测试数据目录重启第二个，进程号改变，图标不变，三者再次分别激活成功。首次三个副本并发启动时，10 秒内有目录锁未就绪，复测改为逐个发起启动并将锁等待上限设为 60 秒。

按 [APFS 测量方法](CLONES.md) 观察，每个副本的常规文件逻辑大小为 1,575,230,481 B，私有块计数均为 0 B，核心框架与原件共享 clone ID。该数字不含 Finder 自定义图标的扩展属性、文件系统元数据、用户数据和缓存，不能理解为总开销为零。

## 复现

在项目根目录运行 `python3 -B experiments/macos/finder_icons.py`。脚本需要同一 APFS 卷上的临时目录、Python 3.9+ 和 Swift 编译器。它会打开空白窗口并短暂切换前台，结束后清理临时实例及应用包。

## 签名结果

- 原版及未改动的克隆通过严格签名校验。
- 设置 Finder 图标后，普通 `codesign --verify` 通过，`spctl --assess --type execute` 返回 `accepted / Notarized Developer ID`。未对这些副本重新签名。
- 同时，`codesign --verify --strict` 报错，原因是 Finder 信息或资源分支。参见 [Apple QA1940](https://developer.apple.com/library/archive/qa/qa1940/_index.html)。因此不能把当前机器允许执行等同于通过所有分发校验。

## 需要区分的行为

图标来自 AppKit 的 `NSRunningApplication.icon`，窗口数来自 Core Graphics。所有实例仍报告相同的应用名与 Bundle ID。此实验没有读取实际 Dock 或 ⌘Tab 界面。进程激活与正常退出通过 AppKit 请求，不等于点击 Dock 图标或按 ⌘Q。

使用不同文件名不会改变 [Chrome 默认数据目录的解析方式](https://chromium.googlesource.com/chromium/src/+/HEAD/docs/user_data_dir.md)。测试始终带 `--user-data-dir`，没有直接双击副本，也没有让它访问默认个人资料。不能假定把副本固定到 Dock 后，冷启动仍会附带这个参数。正式实现需要验证从退出状态启动的路由，并在 Chrome 更新后检查副本版本和图标。
