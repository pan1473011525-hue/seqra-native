# Seqra / 序格

Seqra（序格）是一款本地优先的 macOS 工作排期工具。它围绕“今天要做什么、当前周期推进到哪里、任务属于哪个空间”来组织个人和小团队工作，把任务、空间、分支、周期、回收站、备份和局域网同步放在同一个原生桌面工作区里。

当前主力版本是 SwiftUI 原生 macOS 应用。仓库中也保留 iOS、Android、Windows/Tauri 和 LAN server 代码，用于多端同步与后续跨平台演进；对外展示以 macOS 版为准。

## 最新版本

当前版本：`2.4.0`

`2.4.0` 重点状态：

- macOS 与 iOS 已统一到 2.4.0，macOS 安装包为 `序格-2.4.0-arm64.dmg`，iOS 归档包为 `Seqra-iOS-2.4.0.ipa`；无 Apple 开发者身份的构建环境会产出未签名 IPA，安装前需使用对应团队凭据重签。
- iOS 普通同步采用保留本地修改的增量合并；全量覆盖只保留在高级同步并先创建安全快照。
- 局域网移动端连接使用 HTTPS、证书固定、P-256 请求签名和 nonce 防重放；配对码只能由 Mac 本机授权生成。
- 2.0 工作区模型已落地：空间（Space）、分支（Space Module）、自然周期、任务和今日重点共用本地 SQLite 数据源。
- 主界面采用三栏工作区：左侧导航与空间列表，中间工作区页面，右侧上下文面板。
- 今日页支持按日期管理今日重点，展示任务便签、空间标签和完成概览。
- 周期页支持周、月、季度与全览排期，使用自然周期导航和任务状态甘特表达。
- 任务页支持状态、负责人、优先级、空间/分支、日期、便签、子任务与回收站流转。
- 空间页支持多空间、多分支的任务归类和分支看板。
- 数据页提供按状态、空间和周期的任务统计，用于快速复盘。
- 设置页包含外观、动效、默认字段、本地备份、数据目录、LAN 同步服务等本地配置。
- Debug 构建使用独立数据目录 `~/Library/Application Support/Seqra-Debug`；Release 使用 `~/Library/Application Support/Seqra`。

完整记录见 [CHANGELOG.md](./CHANGELOG.md)、[升级步骤](./docs/Seqra-2.4.0-Upgrade-Optimization-Plan.md) 和 [实现报告](./docs/Seqra-2.4.0-Implementation-Report.md)。

## macOS 实机截图

以下截图来自隔离的 macOS Debug 展示包，数据为演示种子数据，不包含个人真实任务、同步地址或本机隐私内容。演示数据覆盖今日重点、周期排期、任务详情、备注、子任务、空间-分支-任务画布、数据概览和主题切换。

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
- 上下文面板：选中任务或空间后在右侧查看详情，减少频繁弹窗打断。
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

仓库保留 Windows、iOS 和 Android 代码用于跨平台同步演进。当前 README 的产品展示和 release 说明以 macOS 原生版为主。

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

当前仓库为私有项目，未声明公开许可证。
