# iOS Git Boundary Audit

> 审计日期：2025-07-17
> 审计范围：Root 仓库 + ios/Seqra-iOS nested Git

---

## 1. 当前 Git 结构

```
Root Repo (main)
├── docs/
├── windows-tauri/
├── native-mac/
├── android/
├── server/
└── ios/Seqra-iOS/          ← 独立 nested Git 仓库
        ├── .git/
        ├── Seqra-iOS.xcodeproj/
        ├── Seqra-iOS/Assets.xcassets/
        └── Seqra-iOS/*.swift
```

- **Root Remote**: (需确认)
- **iOS Remote**: `https://github.com/pan1473011525-hue/seqra-ios.git`

---

## 2. 文件归属

### 2.1 iOS Nested Repo 已追踪文件 (git ls-files)

| 文件 | Nested Repo 状态 | Root 是否追踪 |
|---|---|---|
| `Seqra-iOS.xcodeproj/project.pbxproj` | tracked | ❌ |
| `Seqra-iOS.xcodeproj/project.xcworkspace/contents.xcworkspacedata` | tracked | ❌ |
| `Seqra-iOS/Assets.xcassets/...` (4 files) | tracked | ❌ |
| `Seqra-iOS/ContentView.swift` | **modified (unstaged)** | ⚠️ TRACKED |
| `Seqra-iOS/Models/TaskModels.swift` | tracked | ❌ |
| `Seqra-iOS/Network/PairingService.swift` | tracked | ❌ |
| `Seqra-iOS/Network/PendingDeleteQueue.swift` | tracked | ❌ |
| `Seqra-iOS/Network/SyncService.swift` | **modified (unstaged)** | ⚠️ TRACKED |
| `Seqra-iOS/Notifications/NotificationScheduler.swift` | tracked | ❌ |
| `Seqra-iOS/Scanner/QRScannerView.swift` | tracked | ❌ |
| `Seqra-iOS/SeqraApp.swift` | tracked | ❌ |
| `Seqra-iOS/SeqraIOSTheme.swift` | **modified (unstaged)** | ❌ |

### 2.2 Root 追踪的 iOS 文件（本应属于 Nested Repo）

| 文件 | Root 追踪 | Nested Repo 状态 | 风险 |
|---|---|---|---|
| `ios/Seqra-iOS/Seqra-iOS/AddToDailyBoardSheet.swift` | ✅ (in git history) | untracked | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/ContentView.swift` | ✅ (in git history) | modified (unstaged) | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/Models/DailyBoardModels.swift` | ✅ (in git history) | untracked | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift` | ✅ (in git history) | untracked | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift` | ✅ (in git history) | untracked | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift` | ✅ (in git history) | modified (unstaged) | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift` | ✅ (in git history) | untracked | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/SwipeActionRow.swift` | ✅ (in git history) | untracked | 🔴 高 |
| `ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift` | ✅ (in git history) | untracked | 🔴 高 |

### 2.3 Nested Repo 独有新文件 (Root 未涉及)

| 文件 | Nested Repo 状态 |
|---|---|
| `Seqra-iOS/Network/SharedModuleStore.swift` | untracked |

---

## 3. 当前问题

### 🔴 严重：Git 边界冲突

**Root 仓库直接管理了 9 个 iOS Swift 源文件**，这些文件物理上位于 `ios/Seqra-iOS/`（独立 Git 仓库）内部。

#### 冲突证据：

1. **Root 有 18 个 commit 直接修改 `ios/Seqra-iOS/` 下的文件：**

   ```
   bf510a7d fix(ios): prevent deleted task resurrection from cache
   59461147 fix(ios): smooth swipe action animations
   8df027ab fix(ios): restore SwipeActionRow on Board/Todo screens
   e274bf59 fix(ios): polish UI — capsule spacing, deadline badge...
   d81834b1 chore(ios): finalize daily placement write sync
   eeadf522 chore(ios): prepare daily task reorder handoff
   e60d0944 feat(ios): add pending daily placement mutations
   ac67d21d feat(ios): add daily task placement creation
   7e6e9b9e feat(ios): add summary copy actions
   2140a760 feat(ios): add readonly summary statistics
   77acab62 feat(ios): add summary entry from today screen
   ab0f5f37 fix(ios): reuse TaskCard in today screen and fix date highlight
   fa5517d4 fix(ios): harden daily board read-only sync
   8edd944f feat(ios): improve today task list experience
   c8fa1c18 feat(ios): sync and display daily board tasks
   9f68c1fc feat(ios): add today screen shell
   759be03d feat(ios): add today tab placeholder
   1a107fb9 feat(ios): add daily board placement model
   ```

2. **iOS Nested Repo 自身只有 5 个 commit：**

   ```
   40f79ca Polish iOS theme and settings layout
   a96b153 Polish iOS navigation motion and secondary pages
   b62eb36 Stabilize iOS sync and task detail flow
   9e75369 Polish iOS flatglass sync UI
   1d4beaf Initial Commit
   ```

3. **Daily Board 功能完全通过 Root 开发**，未进入 iOS Nested Repo 历史。

4. **7 个文件在 Nested Repo 中为 untracked**，但在 Root 中已被追踪和提交。

5. **2 个文件 (ContentView.swift, SyncService.swift) 存在版本分歧**：Nested Repo 中有未暂存的本地修改，Root 也有独立版本。

---

## 4. 风险等级

### 🔴 高风险

| 风险 | 说明 |
|---|---|
| **代码版本分裂** | ContentView.swift 和 SyncService.swift 在 Root 和 Nested Repo 各有一份历史，且 Nested Repo 有未提交修改 |
| **Daily Board 功能归属不明** | 整个 Daily Board 功能链 (7 个文件) 只存在于 Root 历史，Nested Repo 完全不知道这些文件 |
| **未来合并冲突** | 任何人在 Nested Repo 内 `git add` 这些文件后 push，将与 Root 版本产生不可调和的差异 |
| **CI/CD 隐患** | 如果 iOS CI 配置为 checkout Nested Repo，将缺少整个 Daily Board 功能 |

---

## 5. 推荐方案

### 原则

- ✅ 保留平台独立 Git 结构
- ✅ 不迁移到单 Root Monorepo
- ✅ 不删除 nested `.git`
- ✅ 不使用 `git filter-repo` / `git subtree` / `git submodule`

### 推荐目标结构

```
Root (只管理跨平台文档和规范)
├── docs/
├── windows-tauri/
├── native-mac/
├── ios/Seqra-iOS/          ← 独立 Git（iOS 全部代码在此）
├── android/
└── server/
```

### 迁移方案（需确认后执行）

#### 阶段 A：将 Daily Board 代码迁移入 iOS Nested Repo

1. 在 `ios/Seqra-iOS` 内，将当前所有 untracked 的 Daily Board 文件 `git add` + `git commit`：
   ```
   feat(ios): import daily board feature from root history
   ```
2. 将 modified 的 ContentView.swift / SyncService.swift / SeqraIOSTheme.swift 一并提交：
   ```
   fix(ios): reconcile local modifications with root history
   ```
3. Push 到 `origin/main`

#### 阶段 B：从 Root 仓库移除 iOS 源码追踪

1. 从 Root 的 Git 索引中移除 iOS 文件（保留磁盘文件）：
   ```
   git rm --cached ios/Seqra-iOS/Seqra-iOS/*.swift
   git rm --cached ios/Seqra-iOS/Seqra-iOS/Models/*.swift
   git rm --cached ios/Seqra-iOS/Seqra-iOS/Network/*.swift
   ```
2. 确保 `.gitignore` 包含 `ios/Seqra-iOS/`（或确保 nested `.git` 阻止 Root 追踪）
3. Commit:
   ```
   chore(root): stop tracking ios source files — delegated to ios/Seqra-iOS repo
   ```
4. Push

#### 阶段 C：验证

- Root `git ls-files | grep "^ios/"` 应返回空
- `ios/Seqra-iOS` 内所有 Swift 文件已 commit 并 push
- 两端 Git 历史各自独立

---

## 6. 后续 Git 规则

| 规则 | 说明 |
|---|---|
| **iOS 代码修改** | 必须在 `ios/Seqra-iOS` 内提交 |
| **iOS Commit 格式** | `feat(ios):` / `fix(ios):` / `chore(ios):` |
| **Root 允许的范围** | 跨平台文档、产品规范、通用说明、CI 配置 |
| **Root 禁止** | `git add ios/*.swift` 或任何 `ios/Seqra-iOS/` 下的源码文件 |
| **Nested Git** | 永久保留，不迁移、不 subtree、不 submodule |

---

## 7. 审计结论

| 项目 | 状态 |
|---|---|
| Root Git 状态 | main 分支，干净（仅 untracked docs） |
| iOS Nested Git 状态 | main 分支，有 3 modified + 8 untracked |
| Git 边界冲突 | **🔴 存在 — Root 追踪了 9 个 iOS .swift 文件** |
| 风险等级 | **🔴 高 — 代码版本分裂，Daily Board 功能归属 Root 而非 iOS Repo** |
| 推荐方案 | 阶段式迁移：先将代码纳入 iOS Repo → 从 Root 移除 → 建立规则 |
