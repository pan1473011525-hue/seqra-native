# Seqra / 序格

Seqra（序格）是一款本地优先的 macOS 工作排期工具。它围绕“今天要做什么、当前周期推进到哪里、任务属于哪个空间”来组织个人和小团队工作，把任务、空间、分支、周期、回收站、备份和局域网同步放在同一个原生桌面工作区里。

当前主力版本是 SwiftUI 原生 macOS 应用。iOS 在独立仓库维护，本仓库也保留 Android、Windows/Tauri 和 LAN server 代码，用于多端同步与后续跨平台演进；对外展示以 macOS 版为准。

## 最新版本

当前 macOS 版本：`2.8.6 (290)`。iOS 保持 `2.8.0 (283)`。

- macOS 2.8.4 实测修订：今日重点与“接下来”普通任务各自在组内拖动排序，项目实时让位，松手保存，取消恢复原顺序；拖动时轻微摆动，结束后立即停止，并移除拖动排序提示文字及图标。
- 重点排序沿用原有持久化和同步；普通任务排序仅保存在本机，并按查看日期独立记忆，不参与跨端同步，也不改变其他页面的任务顺序。数据库结构和同步协议版本保持不变。
- 本轮按用户要求继续使用 2.8.4（288），同一版本的反复实测修订不递增版本号；曾标为 2.8.5（289）的历史交付继续保留。

- 双端采用一致的米纸、陶橙与毛玻璃视觉语言；macOS 使用两栏工作区和居中翻转详情卡，移除右侧上下文栏。
- iOS 连接管理集中提供“获取 Mac 更新”“同步到 Mac”、按状态出现的冲突入口、配对与高级同步选项。
- 普通同步保留本地修改；全量覆盖收纳在高级同步并先创建安全快照。
- 局域网移动端连接使用 HTTPS、证书固定、P-256 请求签名和 nonce 防重放；配对码由 Mac 本机授权生成。
- 保留空间、分支、自然周期、任务、今日重点、回收站与本地备份能力。
- Debug 使用独立数据目录 `~/Library/Application Support/Seqra-Debug`；Release 使用 `~/Library/Application Support/Seqra`。

本地安装包目录为 `安装包/`；macOS 最新修订交付目录为 `Seqra-2.8.4-拖动修订-20261016/`，包含 `序格-2.8.4-arm64.dmg` 和目录内校验清单。此前 `Seqra-2.8.4/`、`Seqra-2.8.5/` 及其他旧版本 DMG 与历史校验记录保留，不覆盖原交付；额外提取的 `.app` 已按用户要求清理。

iOS 源码独立维护于 [seqra-ios](https://github.com/pan1473011525-hue/seqra-ios)。版本记录见 [CHANGELOG.md](./CHANGELOG.md)，macOS 审核修复验收见 [证据索引](./native-mac/Tests/AuditEvidence.md) 和 [首次布局优化验证](./native-mac/Tests/E4StartupFollowup.md)。

版本与 build 的权威来源为 `native-mac/version.json`。修改后运行 `npm run sync:version` 同步源码元数据，并为新发布添加 CHANGELOG 标题；`npm run verify:version` 校验各配置，打包前也会自动执行。历史版本记录与已交付安装包不会由同步命令改写。

未来交付请将校验清单与被校验文件放在同一交付根目录，运行 `node scripts/package-manifest.cjs create <交付根目录> <相对文件名...>`；接收方运行 `node scripts/package-manifest.cjs verify <交付根目录>`。清单不允许 `..`、绝对路径或符号链接，生成命令也不会覆盖已有清单。

macOS 构建、打包和验证入口在退出时注销并删除临时应用及构建缓存，保留日志、截图与测试结果；详见 [产物清理规则](./docs/seqra-development-rules.md#8-macos-构建打包与验证产物清理)。运行 `npm run verify:mac-artifact-cleanup` 验证清理边界与退出行为。

## 设计与历史资料

- [双端设计源与预览索引](design-previews/README.md)
- [历史审计与验收资料索引](docs/verification/README.md)

## macOS 历史实机截图

以下为早期界面截图，尚未替换为 2.8.0 视觉稿。截图来自隔离的 macOS Debug 展示包，数据为演示种子数据，不包含个人真实任务、同步地址或本机隐私内容。演示数据覆盖今日重点、周期排期、任务详情、备注、子任务、空间-分支-任务画布、数据概览和主题切换。

![今日重点](docs/screenshots/seqra-macos-today.png)

![任务详情与子任务](docs/screenshots/seqra-macos-task-detail.png)

![空间分支任务画布](docs/screenshots/seqra-macos-space-canvas.png)

![周期排期](docs/screenshots/seqra-macos-cycle.png)

![数据概览](docs/screenshots/seqra-macos-data.png)

![设置与本地数据](docs/screenshots/seqra-macos-settings.png)

![暗夜蓝主题切换](docs/screenshots/seqra-macos-settings-theme-dark.png)

## 功能亮点

- 今日重点：按日期挑选关键任务，便于每天开工和收工复盘。
- 周期排期：周、月、季度和全览视角统一导航，快速查看任务时间范围和状态。
- 空间分支：用空间承载项目、客户、产品线或个人领域，再用分支拆分执行阶段。
- 任务管理：创建、编辑、删除、恢复、永久删除；支持负责人、状态、优先级、日期、颜色和便签。
- 任务详情：卡片翻转至窗口中央，子任务和备注独立滚动，背景虚化。
- 本地 SQLite：任务、空间、分支、周期、今日重点和同步状态保存在本机。
- 本地备份：支持自动每日备份和手动备份，便于回滚与迁移。
- 局域网同步：LAN server 随 macOS app 打包，用于同网段移动端安全配对、合并同步和冲突处理。
- 原生体验：SwiftUI + AppKit bridge，保留 macOS 窗口、菜单、快捷键和低干扰交互。
- 外观与动效：浅色/深色/跟随系统，Flat Glass 风格，轻量 hover 与选择动效。

## 技术栈

### macOS

- SwiftUI
- AppKit bridge
- SQLite
- Native macOS menu/window behavior
- Shell packaging scripts with `xcodebuild` and `hdiutil`

### Sync / Server

- Node.js local/LAN sync service
- Pairing、health、tasks、workspace、daily focus、sync API
- 本地网络配对，不依赖云账号

### Cross-platform Code In Repository

- iOS SwiftUI / SwiftData
- Android Kotlin / Jetpack Compose
- Windows Tauri / React / TypeScript / Rust SQLite

## 项目结构

```text
.
├── native-mac/          # 当前主力 SwiftUI macOS 应用
├── server/              # 局域网同步服务端
├── android/             # Android 原生端
├── windows-tauri/       # Windows/Tauri 版本
├── design-previews/     # 主题、卡片配色、设置页等设计预览
├── docs/                # 架构、同步、平台适配和验收文档
├── scripts/             # macOS 构建与打包脚本
├── 安装包/              # 本地生成的安装包输出
├── CHANGELOG.md
└── handoff.md
```

## 本地开发

### 构建 macOS Debug App

```bash
npm run build:mac
```

等价于：

```bash
./scripts/build-native-mac.sh
```

默认构建后会清理 Debug `.app`；需要保留 app 便于本地启动或截图时：

```bash
KEEP_NATIVE_APP=1 ./scripts/build-native-mac.sh
```

### 打包 macOS DMG

```bash
npm run dist:mac
```

等价于：

```bash
./scripts/package-native-mac.sh
```

打包产物默认输出到：

```text
安装包/序格-<version>-arm64.dmg
```

### Windows / Mobile

仓库保留 Windows、iOS 和 Android 代码用于跨平台同步演进。Windows 2.8.1 已同步 Mac 2.8.1 的五项交互并合入本地主线（未推送）；[构建与验证记录](docs/verification/Seqra-Windows-2.8.1/README.md)。当前 README 的产品展示和 release 说明以 macOS 原生版为主。

## 数据与隐私

Seqra 以本地优先为设计原则。macOS Release 数据默认保存在：

```text
~/Library/Application Support/Seqra/seqra.sqlite
```

macOS Debug 构建使用独立目录：

```text
~/Library/Application Support/Seqra-Debug/seqra.sqlite
```

Debug 构建不会从 Release 或旧版数据目录迁移真实数据。README 截图使用 Debug 隔离目录和演示数据生成，不包含个人真实任务、同步地址、设备信息或备份内容。

## 发布

Release 资产使用 macOS DMG：

```text
序格-2.2.0-arm64.dmg
```

本地验证流程包括：

- `./scripts/build-native-mac.sh`
- `./scripts/package-native-mac.sh`
- `hdiutil verify`
- 检查打包后无残留 `.app` 或 `dmg-staging`

## 许可

Seqra 采用 MIT 许可证，详见 [LICENSE](./LICENSE)。

第三方组件遵循各自的许可证，详见 [Lucide 图标许可证](./native-mac/Seqra/LucideIcons/LICENSE)。
