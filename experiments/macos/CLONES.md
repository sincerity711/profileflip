# 修改 Chrome 应用身份的 APFS 克隆实验

2026-12-21 · macOS 27.2.1 arm64 · Google Chrome 159.0.8154.113

**结果**　APFS 能低成本创建测试副本。给副本更换 Bundle ID、名称和图标后，原厂签名失效。本次两种本地签名办法都没有得到可以打开浏览器窗口的独立应用。

| 副本状态 | 静态签名检查 | 启动结果 |
| --- | --- | --- |
| 未改动的 APFS 克隆 | 保留 Google 签名，检查通过 | 本组未启动 |
| 修改 Info.plist、添加图标 | 报告 Info.plist 或签名已改动 | 未启动 |
| 只对外层应用重新做本地签名 | 深度验签通过，主程序没有 Team ID | dyld 拒绝加载 Google 签名的 libaperitif.dylib，报告 Team ID 不同。进程以 SIGABRT 退出，尚未生成 Default 目录 |
| 同时重签当前版本的动态库、框架、嵌套代码及外层应用 | 整包深度验签报告 embedded framework contains modified or invalid version | 按预检规则停止，未启动 |

最后一组已核对当前版本的 libaperitif、Chrome Framework、Renderer 和主程序均为 ad hoc 签名。安装包内有两个框架版本，错误未显示哪个版本有问题。没有验证所有版本的签名一致性，不能据此断言其它签名方式也一定不可行。

这两次测试没有可用的浏览器窗口，因此无法报告独立图标、窗口归属、激活、单独退出或 Dock、⌘Tab 的实测结果。未做 Chrome 更新测试。副本是创建时的快照，不能假定它会随原件自动更新，重新封装后的更新与签名流程也尚未验证。

## 存储测量

| 阶段 | 常规文件逻辑大小 | 常规文件私有字节 |
| --- | ---: | ---: |
| 新建克隆 | 1,575,230,481 B | 0 B |
| 修改标识、名称及图标 | 1,575,580,442 B | 372,736 B |
| 只重签外层应用 | 1,575,543,596 B | 716,800 B |

用 Darwin 的 `getattrlist` 汇总 `ATTR_CMNEXT_PRIVATESIZE`，按 inode 去重。以上三阶段当前版本框架主文件和原件的 `ATTR_CMNEXT_CLONEID` 一致。私有字节衡量立即删除常规文件能释放的空间，未统计目录与其他文件系统元数据、浏览器数据或后续写入。不能把 700 KiB 当成一个可运行浏览器长期占用的空间。

## 复现

在仓库根目录运行，使用同一 APFS 卷上的临时目录。依赖 Python 3.9+、Swift、codesign 和本地安装的 Chrome。两条命令各自创建临时副本和隔离数据目录。若验签失败或浏览器启动失败，脚本返回非零状态。启动失败时 macOS 可能生成崩溃报告。

```sh
python3 -B experiments/macos/clone_probe.py
python3 -B experiments/macos/clone_probe.py --nested
```

探针仅签临时副本，保留主程序的 hardened runtime、library validation、kill、restrict 标志，不添加权限，也不移植 Google 专用授权。原始 Chrome 在测试前后均通过严格深度验签。本次临时文件与临时实例已清理。
