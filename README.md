# Seqra / 序格

Seqra（序格）是一款面向个人和小团队的本地优先工作排期工具。它以周、月、季度和全览为核心视角，帮助用户把任务按模块、负责人、状态和日期组织起来，并在 macOS 上提供轻量、原生、低干扰的排期体验。

当前主力版本是 SwiftUI 原生 macOS 应用。项目中也保留了 Windows Tauri 版本、局域网服务端和早期原型代码，用于后续跨平台与同步能力演进。

## 功能亮点

- 周/月/季度/全览排期视图
- 模块筛选、快速查看、搜索和任务统计
- 任务创建、编辑、删除、回收站恢复
- 任务字段：日期周期、模块、负责人、状态、颜色、便签
- 双击任务进入任务画布，支持文字、图片、缩放、拖拽、复制、层级和基础排版
- 本地 SQLite 存储与本地备份
- macOS 设置页：开机自启动、关闭按钮行为、默认视图、默认任务字段、备份、外观、动效等
- 浅色/深色/跟随系统外观
- Flat glass 风格界面与磨砂玻璃任务卡配色
- 轻量 hover 动效，避免高频全局渲染造成卡顿

## 最新版本

当前版本：`1.3.3`

`1.3.3` 重点改动：

- 新增 macOS 设置页入口和完整设置项
- 加入自定义深色主题，并覆盖主界面、设置页、任务编辑、回收站和任务画布
- 调整任务卡为浅色/深色均可用的磨砂玻璃配色
- 优化任务卡 hover，实现低资源占用的局部悬停反馈
- 修正浅色模式下 hover 覆层过重的问题，保留灰蓝玻璃质感但降低变暗程度
- 输出并验证 `Seqra-1.3.3-arm64.dmg`

完整记录见 [CHANGELOG.md](./CHANGELOG.md)。

## 技术栈

### macOS

- SwiftUI
- AppKit bridge
- SQLite
- Native macOS menu/window behavior
- Shell packaging scripts with `xcodebuild` and `hdiutil`

### Windows / Cross-platform

- Tauri
- React / TypeScript
- Rust SQLite repository

### Server Experiments

- Node.js local/LAN service skeleton
- Read-only API and schema experiments

## 项目结构

```text
.
├── native-mac/          # 当前主力 SwiftUI macOS 应用
├── windows-tauri/       # Windows/Tauri 版本
├── server/              # 局域网同步服务端实验
├── design-previews/     # 主题、卡片配色、设置页等设计预览
├── docs/                # 历史方案和说明文档
├── scripts/             # macOS 构建与打包脚本
├── 安装包/              # 本地生成的安装包输出
├── CHANGELOG.md
└── handoff.md
```

## 本地开发

### 构建 macOS 应用

```bash
npm run build:mac
```

等价于：

```bash
./scripts/build-native-mac.sh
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
安装包/Seqra-<version>-arm64.dmg
```

### Windows 开发

```bash
npm run win:dev
npm run win:web:build
```

Windows 打包脚本仍处于持续迭代阶段，当前 macOS 原生版本是最完整的产品线。

## 数据与隐私

Seqra 以本地优先为设计原则。当前 macOS 版本的数据存储在本机 SQLite 数据库中，并支持本地备份策略。局域网服务端和跨设备同步仍属于后续阶段，不是默认运行依赖。

## 发布

Release 资产使用 macOS DMG：

```text
Seqra-1.3.3-arm64.dmg
```

本地验证流程包括：

- `./scripts/build-native-mac.sh`
- `./scripts/package-native-mac.sh`
- `hdiutil verify`
- 检查打包后无残留 `.app` 或 `dmg-staging`

## 许可

当前仓库为私有项目，未声明公开许可证。
