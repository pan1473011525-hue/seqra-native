# 序格 Windows 客户端

Windows 是序格的另一个桌面客户端。基线已同步至本地 `main@c548e75` 的 **macOS 2.8.1，build 285**，外观依据已确认 Penpot 设计。Windows 当前版本 2.8.1，工作位于独立分支 `codex/windows-2.8-desktop-parity`，尚未合并主线。

此前缺失的智能总结、跟随子任务进度、窗口偏好和新版安全同步已完成实现及当前主机可执行的自动化验证。当前为等待 Windows 实机与真实模型凭据验证的候选版本，未正式签名或发布。本轮五项交互与最终包验证见[2.8.1 交付记录](../docs/verification/Seqra-Windows-2.8.1/README.md)，功能和边界见[完整对齐记录](../docs/windows-2.8-desktop-parity.md)。

## 当前能力

- 2.8.1：日期文字返回今天，日历图标选日；详情右上角弱化完成、右下角“完成编辑”；备注双击原位编辑；详情同容器纵向展开编辑；画布显示已完成开关独立于列表和统计。

- 与 Mac 一致的今日、周期、任务、空间、数据和设置结构：200px 侧栏、两栏工作区、六主题、紧凑今日重点卡、日期直选、继承和排序；任务逾期独立分组、空间/分支关系列和复核开放列表。
- 全窗口居中 720×400 任务详情，备注和子任务独立滚动；子任务编辑/排序/状态/删除、跟随与手动进度、完成确认、撤销/重做、工作文件夹和回收站。
- 按设计 12/13 实现空间概览、真实任务/分支数、暂不分类区和可折叠的开放分支列表；保留画布、键盘与右键菜单。Mac 20 图标及保存的空间颜色、分支六种明暗主题配色与恢复自动；保存失败保留草稿，重复提交保护，完整资料一次原子保存。
- DeepSeek / OpenAI / 自定义兼容接口分段设置、地址和模型/密钥双列、连接测试、本地摘要与智能总结、生成/取消/重试、编辑和版本历史。周期证据来自实际活动；模型来源校验避免把未经提供的任务当作事实。
- 协议 5 局域网安全配对、证书指纹固定、设备签名、设备撤销、冲突处理和今日重点操作队列。设备私钥由 Windows DPAPI 保护，模型密钥由 Windows 凭据管理器按端点隔离保存。
- 窗口关闭隐藏/退出、托盘、开机启动、恢复窗口、系统外观和减少动态效果；Windows 系统边框、文件选择器、资源管理器和 NSIS 安装器。
- SQLite 备份 1–60 份保留步进器、手动/自动备份、最近备份与目录入口；恢复取消不执行，失败可重试，校验后创建安全快照并恢复刷新。业务数据通过 Repository / Tauri 写入 SQLite，不用 localStorage 作为业务数据兜底。
- Ctrl+N 新建、Ctrl+F 搜索、Ctrl+, 设置、Ctrl+Z 撤销、Ctrl+Shift+Z / Ctrl+Y 重做。文本编辑保留原生撤销，弹层阻止背景全局操作。

采用 Tauri 2 / React / TypeScript / Rust / SQLite。Mac 和 iOS 客户端源码未改动；共享 `server/` 为本轮跨端安全兼容做了必要修改：内置 crypto 证书生成、空间/分支乐观锁与完整冲突记录、依赖修复和回归。Windows 打包继续复用这套共享服务。首轮 `proxy-addr`、`qs` 及前端工具链的依赖问题已更新修复，当前审计结果以最终验证记录为准。

## 开发与浏览器检查

在 `windows-tauri/` 目录执行。需要支持当前 Vite 的 Node、npm、Rust 工具链；浏览器测试使用已安装的 Google Chrome，Playwright 已锁定为开发依赖。

```sh
npm ci
npm run build
npm run test:unit
```

启动开发服务，并在另一个终端执行浏览器套件：

```sh
npm run dev
```

```sh
SEQRA_TEST_OUTPUT=../docs/verification/Seqra-Windows-2.8.1 npm run test:browser
```

整套浏览器回归使用 `http://127.0.0.1:1420`，证据默认输出到 `docs/verification/Seqra-Windows-2.8.0/`；所有写入证据的套件支持 `SEQRA_TEST_OUTPUT`，部分单套脚本另支持 `SEQRA_TEST_URL`，安全同步套件仍使用固定的本地入口。已有 Playwright 的主机可设置 `PLAYWRIGHT_MODULE=/absolute/path/to/playwright`，否则直接使用 `npm ci` 安装的版本。

`test:unit` 包含任务进度、周期日期边界、总结事实、同步协议和分支颜色；`test:browser` 汇总桌面、偏好、模型与备份设置、进度确认、任务分组/复核、今日/周期、总结、网络界面、同步 store、空间开放列表与分支颜色、回收站、字段键盘和数据明细测试。浏览器只注入内存中的虚构 Tauri 命令，不读取正式数据库，不调用收费模型；最终测试总数由交付验证目录统一记录。历史单套入口 `npm run test:desktop` 仍可用，但不能代替完整 `test:browser`。

## 原生代码与共享服务检查

以下 harness 直接编译生产 Rust 模块；SQLite 和凭据测试数据放在隔离的临时目录。当前验证主机为 macOS。运行模型 HTTPS 夹具需要 PATH 中可找到 Node 和 OpenSSL；正式 Windows 内置服务生成证书不依赖 OpenSSL。

```sh
cargo test --locked --manifest-path tests/storage-harness/Cargo.toml
cargo test --locked --manifest-path tests/desktop-harness/Cargo.toml
cargo test --locked --manifest-path tests/summary-harness/Cargo.toml
cargo test --locked --manifest-path tests/network-harness/Cargo.toml
```

有完整 Cargo 缓存时可追加 `--offline`。`network-harness` 支持用 `NODE_TEST_BINARY` 指定 Node 的绝对路径。覆盖 SQLite 真实保存和迁移、无效备份拒绝与安全恢复、窗口几何、HTTPS/重定向/错误响应、证书指纹与请求签名；这些不是 Windows 系统凭据 API 的实际运行测试。

共享服务依赖和回归从同一目录执行：

```sh
npm --prefix ../server ci
npm --prefix ../server run verify:v2-sync
npm --prefix ../server run verify:v2-migration
npm --prefix ../server run verify:v2-security
npm --prefix ../server run verify:v2-transport
npm --prefix ../server audit --omit=dev
npm audit
```

服务测试使用临时数据库；`verify:v2-sync` 中拒绝旧协议的错误输出属于预期用例，以最终退出状态和断言结果判断。Node 原生 SQLite 模块需与运行测试的主机架构匹配。

## Windows 检查与打包

安装 Rust Windows 目标、cargo-xwin、LLVM/MSVC SDK 和 NSIS 后，可在已配置的 macOS 交叉工具链上执行：

```sh
cargo xwin check --locked --manifest-path src-tauri/Cargo.toml --target x86_64-pc-windows-msvc
npm run dist:win:mac-cross
```

Windows 开发机安装 Tauri 所需工具链、WebView2 和 NSIS 后，可执行：

```sh
npm run tauri:dev
npm run dist:win
```

Windows 原生打包脚本已通过 PowerShell 解析检查，其实际执行仍需 Windows 设备验证。打包脚本校验下载的 Node / SQLite 运行资源，使用锁定依赖并在构建失败时停止；macOS 脚本自动使用 ASCII 构建副本避免 NSIS 处理中文路径的问题。

安装器和完整便携 ZIP 输出到项目根 `安装包/`。便携包必须连同内置 Node、SQLite 原生模块及共享服务资源一起使用，单独复制 exe 不构成完整便携应用。最终文件清单、构建记录和包校验由[交付验证目录](../docs/verification/Seqra-Windows-2.8.1/README.md)统一记录。

## 尚须实机或真实凭据验证

- Windows 安装/升级/卸载、WebView2、字体与多档 DPI、多显示器、IME、托盘、开机启动、窗口恢复、资源管理器，以及重启后数据和备份恢复。
- Windows 账户下 DPAPI 与凭据管理器的真实读写/迁移；防火墙、网卡发现，Windows 与 Mac/iOS 的实际局域网配对和断网恢复。
- 真实模型账户、密钥、模型可用性、额度、实际网络与生成质量。本轮未调用付费模型，也未宣称已验证服务商连通性。
- 正式代码签名和签名安装器发布；41 画板的对应关系已记录，但未宣称所有主题/状态都逐像素验收。

分项证据：[总结](../docs/verification/Seqra-Windows-2.8.0/summary-validation.md) · [安全同步](../docs/verification/Seqra-Windows-2.8.0/network-validation.md) · [空间、进度与数据](../docs/verification/Seqra-Windows-2.8.0/space-task-data-validation.md) · [模型与备份设置](../docs/verification/Seqra-Windows-2.8.0/model-backup-settings-validation.md) · [设计覆盖](../docs/verification/Seqra-Windows-2.8.0/desktop-design-coverage.md)。

### 检查保存后的交付包

macOS 交叉打包完成后，使用可用的 7-Zip 命令核对 NSIS 解包内容、便携 ZIP、PE 架构、用户数据排除与源码副本：

```sh
python3 scripts/verify-windows-package.py --build-root /private/tmp/seqra-windows-2.8-build --seven-zip /path/to/7zz
```

此脚本验证实际保存文件，不会执行 Windows 程序。安装器与便携程序的 Tauri 包类型标记不同，脚本只允许这 3 个字节的明确差异，其余内容需完全一致。
