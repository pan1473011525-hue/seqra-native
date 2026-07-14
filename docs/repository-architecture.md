# Seqra Repository Architecture

> 最后更新：2025-07-17
> 基于 iOS Git 边界迁移后的最终架构

---

## 1. Repository Boundary

### Root Repository (`seqra-native`)

**路径**：`/Users/monarch/Documents/工作快速排期`

**职责**：

| 目录 | 内容 | Git 管理 |
|---|---|---|
| `docs/` | 产品规范、架构文档、跨平台协议 | Root |
| `native-mac/` | macOS App（Swift + SwiftUI） | Root |
| `windows-tauri/` | Windows App（Tauri + Rust） | Root |
| `android/` | Android App（Kotlin + Jetpack Compose） | Root |
| `server/` | LAN Server（Go） | Root |

**禁止**：
- 修改 `ios/Seqra-iOS/` 下的任何文件
- `git add ios/Seqra-iOS/` （.gitignore 已阻止）

### iOS Repository (`seqra-ios`)

**路径**：`ios/Seqra-iOS/`

**Remote**：`https://github.com/pan1473011525-hue/seqra-ios.git`

**职责**：

| 内容 | 说明 |
|---|---|
| `Seqra-iOS/*.swift` | 所有 Swift 源代码 |
| `Seqra-iOS.xcodeproj/` | Xcode 工程文件 |
| `Seqra-iOS/Assets.xcassets/` | 资源文件 |

**iOS 代码修改**：必须在 `ios/Seqra-iOS/` 内提交和 push。

---

## 2. 为什么采用独立客户端 Git

Seqra 采用**每平台一个 Git 仓库**的架构（iOS 独立，其余在 Root），出于以下原因：

| 原因 | 说明 |
|---|---|
| **生命周期独立** | 每个平台的发布节奏、版本号、审核流程完全不同 |
| **技术栈隔离** | Swift/iOS、Kotlin/Android、Rust/Windows、SwiftUI/macOS — 互不依赖 |
| **避免代码污染** | 跨平台的 Swift 文件（macOS vs iOS）容易混淆；独立仓库强制隔离 |
| **CI/CD 清晰** | 每个仓库有独立的构建流水线，不会因为一个平台的变更触发其他平台的构建 |
| **历史设计决策** | iOS 开发初期就刻意建立了独立 `seqra-ios` 仓库，迁移时保留此设计 |

> **注意**：macOS 和 Android 当前在 Root 仓库中，因为它们与跨平台协议和 server 共享较多的基础设施。未来如果规模增大，可考虑独立。

---

## 3. Git 规则

### 修改代码时

| 平台 | 进入目录 | Commit 格式 |
|---|---|---|
| **iOS** | `ios/Seqra-iOS/`（独立 Git） | `feat(ios):` / `fix(ios):` / `chore(ios):` |
| **macOS** | `native-mac/` | `feat(mac):` / `fix(mac):` |
| **Windows** | `windows-tauri/` | `feat(windows):` / `fix(windows):` |
| **Android** | `android/` | `feat(android):` / `fix(android):` |
| **Server** | `server/` | `feat(server):` / `fix(server):` |
| **跨平台文档/规范** | `docs/` | `docs:` |

### Root 禁止

- ❌ 修改 `ios/Seqra-iOS/` 下的 Swift 文件
- ❌ `git add ios/Seqra-iOS/`（已被 `.gitignore` 阻止）
- ❌ 在 Root commit 中包含 iOS 源码变更

### iOS 修改流程

```bash
cd ios/Seqra-iOS
# 修改 Swift 代码...
git add -A
git commit -m "feat(ios): description"
git push origin main
```

### Push 规则

- iOS push 只推送到 `seqra-ios` remote
- Root push 只推送到 `seqra-native` remote
- 两者互不干扰

---

## 4. 当前项目结构

```
seqra-native (Root)
├── docs/
│   ├── repository-architecture.md      ← 本文档
│   ├── ios-git-boundary-audit.md
│   ├── ios-git-migration-map.md
│   ├── ios-git-migration-plan.md
│   └── ...
├── native-mac/                          ← macOS App
├── windows-tauri/                       ← Windows App
├── android/                             ← Android App
├── server/                              ← LAN Server
├── .gitignore                           ← 含 ios/Seqra-iOS/ 规则
└── ios/
    └── Seqra-iOS/   ← 独立 Git 仓库 (seqra-ios)
            ├── .git/
            ├── Seqra-iOS.xcodeproj/
            ├── Seqra-iOS/Assets.xcassets/
            └── Seqra-iOS/*.swift
```

### Git Remote 对照

| 仓库 | Remote |
|---|---|
| Root | `github.com/pan1473011525-hue/seqra-native.git` |
| iOS | `github.com/pan1473011525-hue/seqra-ios.git` |

### 迁移标签

| 仓库 | Tag | 用途 |
|---|---|---|
| Root | `pre-ios-boundary-migration` | 迁移前回滚点 |
| iOS | `pre-ios-nested-boundary-migration` | 迁移前回滚点 |
| iOS | `ios-boundary-migrated-v1` | 边界稳定版本 |

---

## 5. 开发入门

### 新成员入职

1. Clone Root：
   ```bash
   git clone https://github.com/pan1473011525-hue/seqra-native.git
   ```

2. Clone iOS（独立仓库）：
   ```bash
   cd seqra-native/ios
   git clone https://github.com/pan1473011525-hue/seqra-ios.git Seqra-iOS
   ```

3. iOS 代码在 `ios/Seqra-iOS/` 内独立管理
4. Root `.gitignore` 已阻止 Root 追踪 iOS 文件

### 常见错误

| 错误 | 正确做法 |
|---|---|
| 在 Root 提交 iOS 文件 | 进入 `ios/Seqra-iOS/` 提交 |
| `cd ios/Seqra-iOS && git push` 推到 Root | iOS remote 是 `seqra-ios`，push 自动走正确 remote |
| Root `git status` 显示 iOS 变化 | .gitignore 已阻止，如仍出现请检查 |
