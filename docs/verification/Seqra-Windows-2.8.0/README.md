# 序格 Windows 2.8.0 · 实机验收交付

基线：Mac `main@250b312`，2.8.0 / build 284。独立分支：`codex/windows-2.8-desktop-parity`，未合并、未推送。

本轮补齐任务进度与撤销、周期边界、空间操作、智能总结与历史、Windows 窗口偏好、备份恢复、新版安全配对和同步。外观以已确认的 Penpot 设计为依据，保留 Windows 原生标题栏、文件选择器、Ctrl 快捷键和系统凭据存储。

[界面截图索引](index.html) · [41 画板覆盖矩阵](desktop-design-coverage.md) · [实现与数据边界](../../windows-2.8-desktop-parity.md) · [复现命令](../../../windows-tauri/README.md)

## 实施与回归证据

- 任务：备注与子任务自动推进、手动状态及恢复跟随、未完成子项确认、真实子项时间、队列保存、撤销/重做失败重试；逾期分组、复核筛选和定位。见 `progress-tests.json`、`task-progress-browser-tests.json`、`task-page-browser-tests.json`。
- 今日与周期：重点继承/去重/排序、年月末切换、跨年与季度第 14 周、日期与字段键盘。见 `cycle-boundary-tests.json`、`cycle-today-browser-tests.json`、`fields-keyboard-tests.json`。
- 空间与回收站：空间/分支的真实编辑、失败保留草稿、图标及颜色持久化、画布/列表/未分类、任务归属、父子恢复事务和永久删除保护。见 `space-parity-browser-tests.json`、`branch-color-browser-tests.json`、`trash-parity-browser-tests.json`。
- 总结：本地摘要、模型配置、原生 HTTPS、取消/重试、来源校验、编辑及历史。生产网络客户端在临时 HTTPS 服务上验证重定向、不可信证书、状态错误、无效/过大响应；未使用用户密钥或调用付费模型。[总结验证](summary-validation.md)。
- 同步：协议 5、TLS 证书固定、设备签名、DPAPI 身份保存、二维码期限和设备撤销、持久焦点队列、服务源切换、逐条确认、显式冲突与重试；同步失败或忙碌时不显示可用二维码。[网络验证](network-validation.md)。
- 存储与备份：直接包含生产 Rust / SQLite 代码，在临时 APPDATA 验证旧库迁移、事务回滚、活动记录、焦点队列、备份保留、坏库拒绝、恢复前安全快照和恢复后的服务版本重建。见 `storage-tests.log`。
- Windows 集成：目标平台原生代码检查、窗口几何测试、桌面偏好 UI、PowerShell 脚本解析；安装器和便携包由同一源码交叉构建。见 `windows-check.log`、`desktop-native-tests.log`、`desktop-preferences-tests.json`、`powershell-parser.json`。
- 依赖审计：前端与共享服务当前均为零已知漏洞，记录于 `frontend-audit.json` / `server-audit.json`。共享服务必要修改已通过同步、迁移、安全、传输四项回归，见 `final-server-*.log`。

浏览器测试使用 Chromium、虚构数据和 Tauri 命令模拟；不是 Windows 实机运行证据。原生测试另行直接调用生产代码。Mac / iOS 源码未改动，测试未打开真实用户工作库。

## Windows 实机验收顺序

1. 安装器安装、升级覆盖、卸载；完整便携包解压启动。检查 WebView2、中文安装路径、版本和首次启动。
2. 100/125/150/200% DPI、系统字体与中文输入法、最小窗口、多显示器断开后的窗口位置；托盘打开/退出、关闭行为、自启动、单实例。
3. 创建空间/分支/任务/子任务，重点排序、周期与复核，退出再开；手动/自动备份、恢复与恢复前安全副本，文件夹选择和资源管理器。
4. 在同一局域网将 Windows 与 Mac / 手机配对；校验证书、过期二维码、设备移除、断网恢复、双端修改冲突及今日重点顺序。检查 Windows 防火墙提示。
5. 填写实际模型账户配置，验证 Windows 凭据管理器、服务商连通性、生成/取消/编辑/历史。此项可能产生所选服务商的 API 费用。

应用和安装器尚未正式签名。正式发布签名与合并主线属于后续发布动作；本交付用于实机验收。没有把构建成功等同于 Windows 安装成功，也没有宣称 41 画板全部主题/状态已逐像素验收。

## 最终文件与统一回归

- **15 组浏览器回归，322 项通过，未捕获异常 0**；46 项编号逻辑检查及网络契约套件通过。
- 生产 Rust 测试：存储 1 个集成场景、窗口几何 5 项、签名/TLS 1 项、模型 HTTPS 2 项通过；共享服务 4 组回归通过。
- TypeScript/Vite 生产构建、Windows x64 原生构建和 NSIS 打包通过。保留的警告为混合静态/动态导入、旧库未使用方法，以及交叉打包/未签名提示。
- [Windows x64 安装器](../../../安装包/Seqra-2.8.0-windows-installer.exe)：30,241,066 字节。
- [完整便携 ZIP](../../../安装包/Seqra-2.8.0-windows-portable.zip)：44,239,796 字节。解压后运行 `Seqra.exe`，保留同目录下的 `resources`。
- ZIP CRC 通过；957 个文件，包括 x64 主程序、Windows Node 和 SQLite 原生模块。未发现用户数据库、服务数据、证书或私钥文件。
- 已实际解压 NSIS，资源与便携包逐文件 SHA-256 一致；两个主程序仅存在 Tauri 预期的包类型标记差异（`UNK` / `NSS`，3 字节），除此之外逐字节一致。
- 57 个应用源码/配置与构建副本一致，14 个共享服务文件与包内文件一致，前端 dist 与本机通过回归的生产构建一致。

可核对记录：[包内容和哈希](package-verification.json)、[SHA256SUMS](SHA256SUMS)、[统一测试统计](validation-summary.json)、[打包日志](windows-build.log)、[安装器解包日志](installer-extraction.log)。

安装器 SHA-256：`ef164d601cb6a8f86e42cf6ef9bcaec2e73e82a3f5685c3da9f107103b43c992`

便携 ZIP SHA-256：`4254eb29a4d549e927a653b4604363a30c46baf78057dabadbeb2ec3f976c5cc`
