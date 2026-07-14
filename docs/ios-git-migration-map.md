# iOS Git 迁移映射

> 基于 `docs/ios-git-boundary-audit.md` 审计结果的详细迁移分析
> 状态：只读分析，不执行迁移

---

## 1. Root 追踪的 9 个 Swift 文件 — 逐文件明细

### 1.1 ContentView.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/ContentView.swift` |
| Root 首次 commit | `759be03d feat(ios): add today tab placeholder` |
| Root 最后 commit | `bf510a7d fix(ios): prevent deleted task resurrection from cache` |
| Root 总 commit 数 | **12** |
| 当前磁盘内容来源 | Root HEAD（sha `74f86f68`, 4120 行） |
| Nested Repo 状态 | **modified (unstaged)** — Nested HEAD 是旧版 4024 行 |
| 版本差异 | 🔴 **磁盘 = Root HEAD ≠ Nested HEAD（差 96 行 Daily Board 集成代码）** |

Root commit 链：
```
bf510a7d fix(ios): prevent deleted task resurrection from cache
59461147 fix(ios): smooth swipe action animations
8df027ab fix(ios): restore SwipeActionRow on Board/Todo screens
e274bf59 fix(ios): polish UI — capsule spacing, deadline badge...
d81834b1 chore(ios): finalize daily placement write sync
e60d0944 feat(ios): add pending daily placement mutations
77acab62 feat(ios): add summary entry from today screen
ab0f5f37 fix(ios): reuse TaskCard in today screen and fix date highlight
8edd944f feat(ios): improve today task list experience
c8fa1c18 feat(ios): sync and display daily board tasks
9f68c1fc feat(ios): add today screen shell
759be03d feat(ios): add today tab placeholder
```

### 1.2 SyncService.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift` |
| Root 首次 commit | `c8fa1c18 feat(ios): sync and display daily board tasks` |
| Root 最后 commit | `e274bf59 fix(ios): polish UI ...` |
| Root 总 commit 数 | **7** |
| 当前磁盘内容来源 | Root HEAD（sha `b37879b0`, 577 行） |
| Nested Repo 状态 | **modified (unstaged)** — Nested HEAD 是旧版 366 行 |
| 版本差异 | 🔴 **磁盘 = Root HEAD ≠ Nested HEAD（差 211 行：DailyPlacement + Modules + 新方法）** |

Root commit 链：
```
e274bf59 fix(ios): polish UI — capsule spacing, deadline badge...
d81834b1 chore(ios): finalize daily placement write sync
eeadf522 chore(ios): prepare daily task reorder handoff
e60d0944 feat(ios): add pending daily placement mutations
ac67d21d feat(ios): add daily task placement creation
fa5517d4 fix(ios): harden daily board read-only sync
c8fa1c18 feat(ios): sync and display daily board tasks
```

### 1.3 TodayScreen.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift` |
| Root 首次 commit | `9f68c1fc feat(ios): add today screen shell` |
| Root 最后 commit | `59461147 fix(ios): smooth swipe action animations` |
| Root 总 commit 数 | **11** |
| 当前磁盘内容来源 | Root HEAD（290 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

### 1.4 SummaryScreen.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift` |
| Root 首次 commit | `77acab62 feat(ios): add summary entry from today screen` |
| Root 最后 commit | `7e6e9b9e feat(ios): add summary copy actions` |
| Root 总 commit 数 | **3** |
| 当前磁盘内容来源 | Root HEAD（439 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

### 1.5 SwipeActionRow.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/SwipeActionRow.swift` |
| Root 首次 commit | `59461147 fix(ios): smooth swipe action animations` |
| Root 最后 commit | `59461147`（仅 1 个 commit） |
| Root 总 commit 数 | **1** |
| 当前磁盘内容来源 | Root HEAD（138 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

### 1.6 DailyBoardModels.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/Models/DailyBoardModels.swift` |
| Root 首次 commit | `1a107fb9 feat(ios): add daily board placement model` |
| Root 最后 commit | `1a107fb9`（仅 1 个 commit） |
| Root 总 commit 数 | **1** |
| 当前磁盘内容来源 | Root HEAD（55 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

### 1.7 DailyPlacementMutationStore.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift` |
| Root 首次 commit | `e60d0944 feat(ios): add pending daily placement mutations` |
| Root 最后 commit | `eeadf522 chore(ios): prepare daily task reorder handoff` |
| Root 总 commit 数 | **2** |
| 当前磁盘内容来源 | Root HEAD（165 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

### 1.8 DailyPlacementStore.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift` |
| Root 首次 commit | `c8fa1c18 feat(ios): sync and display daily board tasks` |
| Root 最后 commit | `fa5517d4 fix(ios): harden daily board read-only sync` |
| Root 总 commit 数 | **2** |
| 当前磁盘内容来源 | Root HEAD（96 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

### 1.9 AddToDailyBoardSheet.swift
| 维度 | 值 |
|---|---|
| 路径 | `ios/Seqra-iOS/Seqra-iOS/AddToDailyBoardSheet.swift` |
| Root 首次 commit | `ac67d21d feat(ios): add daily task placement creation` |
| Root 最后 commit | `e60d0944 feat(ios): add pending daily placement mutations` |
| Root 总 commit 数 | **2** |
| 当前磁盘内容来源 | Root HEAD（161 行） |
| Nested Repo 状态 | untracked（磁盘 = Root HEAD） |

---

## 2. Nested Repo 中所有 Swift 文件 — 逐文件状态

### 2.1 已被 Nested Repo 追踪的文件

| 文件 | Nested 首次 commit | Nested 最后 commit | Root 是否有历史 | 版本差异 |
|---|---|---|---|---|
| `ContentView.swift` | `1d4beaf Initial Commit` | `40f79ca Polish iOS theme` | ✅ 12 commits | 🔴 **严重** — 磁盘(=Root HEAD) ≠ Nested HEAD |
| `SyncService.swift` | `9e75369 Polish iOS flatglass` | `b62eb36 Stabilize iOS sync` | ✅ 7 commits | 🔴 **严重** — 磁盘(=Root HEAD) ≠ Nested HEAD |
| `SeqraIOSTheme.swift` | `40f79ca Polish iOS theme` | `40f79ca`（仅 1 个） | ❌ | 🟡 **仅 Nested 本地修改**（调色板暗色值调整） |
| `TaskModels.swift` | `9e75369 Polish iOS flatglass` | `b62eb36 Stabilize iOS sync` | ❌ | ✅ 无冲突 |
| `PairingService.swift` | `9e75369 Polish iOS flatglass` | `9e75369`（仅 1 个） | ❌ | ✅ 无冲突 |
| `PendingDeleteQueue.swift` | `9e75369 Polish iOS flatglass` | `9e75369`（仅 1 个） | ❌ | ✅ 无冲突 |
| `NotificationScheduler.swift` | `b62eb36 Stabilize iOS sync` | `b62eb36`（仅 1 个） | ❌ | ✅ 无冲突 |
| `QRScannerView.swift` | `9e75369 Polish iOS flatglass` | `9e75369`（仅 1 个） | ❌ | ✅ 无冲突 |
| `SeqraApp.swift` | `9e75369 Polish iOS flatglass` | `9e75369`（仅 1 个） | ❌ | ✅ 无冲突 |

### 2.2 Nested Repo 未追踪的文件

| 文件 | 磁盘行数 | 磁盘内容 = Root HEAD? | Root 有历史? |
|---|---|---|---|
| `AddToDailyBoardSheet.swift` | 161 | ✅ 完全相同 | ✅ (2 commits) |
| `DailyBoardModels.swift` | 55 | ✅ 完全相同 | ✅ (1 commit) |
| `DailyPlacementMutationStore.swift` | 165 | ✅ 完全相同 | ✅ (2 commits) |
| `DailyPlacementStore.swift` | 96 | ✅ 完全相同 | ✅ (2 commits) |
| `SharedModuleStore.swift` | 16 | ⬜ 仅 Nested 存在 | ❌ Root 未追踪 |
| `SummaryScreen.swift` | 439 | ✅ 完全相同 | ✅ (3 commits) |
| `SwipeActionRow.swift` | 138 | ✅ 完全相同 | ✅ (1 commit) |
| `TodayScreen.swift` | 290 | ✅ 完全相同 | ✅ (11 commits) |

---

## 3. Daily Board 新增文件归属分析

| 文件 | Root 历史深度 | Nested 历史深度 | 唯一 Git 归属 |
|---|---|---|---|
| `DailyBoardModels.swift` | 1 commit | 0 | **Root** |
| `DailyPlacementMutationStore.swift` | 2 commits | 0 | **Root** |
| `DailyPlacementStore.swift` | 2 commits | 0 | **Root** |
| `AddToDailyBoardSheet.swift` | 2 commits | 0 | **Root** |
| `SummaryScreen.swift` | 3 commits | 0 | **Root** |
| `SwipeActionRow.swift` | 1 commit | 0 | **Root** |
| `TodayScreen.swift` | 11 commits | 0 | **Root** |
| `SharedModuleStore.swift` | 0 | 0 | **无（仅磁盘文件）** |

**结论：所有 Daily Board 代码的 Git 历史仅存在于 Root 仓库。Nested Repo 的 Git 历史对其完全无知。**

### 冲突热点：ContentView.swift + SyncService.swift

这是最严重的两个文件——双方仓库都有独立 Git 历史，且当前磁盘版本（=Root HEAD）已覆盖 Nested Repo 工作树：

```
ContentView.swift (Nested HEAD:  4024 行, 5 commits)
ContentView.swift (磁盘/Root:    4120 行, 12 commits)  ← 当前磁盘

SyncService.swift (Nested HEAD:  366 行, 2 commits)
SyncService.swift (磁盘/Root:    577 行, 7 commits)     ← 当前磁盘
```

**这 96 行和 211 行的差距就是整个 Daily Board 功能的 UI 集成和网络层变更。**

---

## 4. 迁移策略

### 方案 A：Root 历史迁移到 iOS Repo（推荐）

**操作：**
1. 在 Nested Repo 中 `git add` 所有 untracked Daily Board 文件
2. 将 modified 的 ContentView.swift / SyncService.swift / SeqraIOSTheme.swift 一并 stage
3. 做一次大 commit（或按文件拆分 commit），引用 Root commit SHA 作为来源
4. Push 到 `origin/main`
5. 从 Root `git rm --cached` 移除这 9 个文件 + 更新 `.gitignore`
6. Root 新增 commit: `chore(root): delegate ios source tracking to ios/Seqra-iOS repo`

**优点：**
- 保持平台独立 Git 的原始设计意图
- iOS Repo 获得完整代码所有权
- Root 干净隔离跨平台文档

**风险：**
- 🟡 Nested Repo 的 commit 历史无法还原 Root 中的 18 个细粒度 commit（丢失逐 commit 的 blame 信息）
- 🟡 需要在 commit message 中手动记录 Root commit 引用以保留溯源
- 🟢 无数据丢失风险（磁盘文件 = Root HEAD）

---

### 方案 B：Nested Repo 吸收 Root 历史（git replace / graft）

**操作：**
1. 使用 `git format-patch` 从 Root 提取 18 个 iOS commit 为 patch 文件
2. 在 Nested Repo 中 `git am` 应用这些 patch
3. 从 Root 移除追踪
4. 可选：用 `git replace` 建立历史桥接

**优点：**
- 保留完整的逐 commit 历史和 blame 信息
- iOS Repo 拥有完整的 Daily Board 开发历史

**风险：**
- 🔴 高复杂度 — 路径映射需要处理 `ios/Seqra-iOS/Seqra-iOS/` → `Seqra-iOS/` 的转换
- 🔴 冲突风险 — ContentView.swift 和 SyncService.swift 在两个仓库有独立且分歧的历史，`git am` 可能大量冲突
- 🔴 Root 和 Nested Repo 的文件布局不完全一致（Root 追踪了 9 个文件但 Nested 已有自己的文件集）
- 🔴 不可逆 — 一旦执行难以回滚

---

### 方案 C：保持 Root 管理部分 iOS 代码（不推荐）

**操作：**
- 不做任何迁移
- 制定规则：部分 iOS 文件由 Root 管理，部分由 Nested Repo 管理

**优点：**
- 零迁移成本
- 不改变现有 Git 历史

**风险：**
- 🔴 边界持续模糊 — ContentView.swift 和 SyncService.swift 的版本分裂不会自动解决
- 🔴 新人入职困惑 — 无法确定在哪里提交 iOS 代码
- 🔴 CI/CD 隐患 — 任何 checkout Nested Repo 的流程都会缺少 Daily Board 功能
- 🔴 技术债务积累 — 未来合并 Root 和 Nested 版本越来越困难
- 🔴 违背原始设计决策（"iOS 开发初期刻意建立独立 Git 仓库"）

---

## 5. 推荐路径：方案 A（简化版）

基于原始设计意图和安全考虑，推荐方案 A：

```
Phase 1: iOS Repo 吸收代码（1 次大 commit）
  cd ios/Seqra-iOS
  git add -A  # stage 所有 modified + untracked
  git commit -m "feat(ios): absorb daily board feature from root history

  Source: Root commits 1a107fb9..bf510a7d (18 commits)
  Files imported: ContentView.swift, SyncService.swift, TodayScreen.swift,
  SummaryScreen.swift, SwipeActionRow.swift, DailyBoardModels.swift,
  DailyPlacementStore.swift, DailyPlacementMutationStore.swift,
  AddToDailyBoardSheet.swift, SharedModuleStore.swift, SeqraIOSTheme.swift"
  git push

Phase 2: Root 移除 iOS 文件追踪
  cd /Users/monarch/Documents/工作快速排期
  git rm --cached ios/Seqra-iOS/Seqra-iOS/*.swift
  git rm --cached ios/Seqra-iOS/Seqra-iOS/Models/*.swift
  git rm --cached ios/Seqra-iOS/Seqra-iOS/Network/*.swift
  echo "ios/Seqra-iOS/" >> .gitignore  # 或确认 nested .git 阻止追踪
  git commit -m "chore(root): delegate ios source tracking to ios/Seqra-iOS repo"
  git push

Phase 3: 验证
  - Root: git ls-files | grep "^ios/" 应为空
  - Nested: git status 应 clean
  - Nested: git log 应包含新 commit
```

---

## 6. 关键事实速查

| 问题 | 答案 |
|---|---|
| Root 追踪了几个 .swift? | 9 个 |
| Nested Repo 追踪了几个 .swift? | 10 个（另有 8 个 untracked + 1 独占 untracked） |
| 磁盘文件归属于谁? | **全部 = Root HEAD 版本** |
| 哪个文件是 Nested Repo 独有的新文件? | `SharedModuleStore.swift`（16 行，两边 Git 历史都没有） |
| 最严重的版本分裂? | ContentView.swift（Root: 12 commits vs Nested: 5 commits） |
| 如果现在从 Nested Repo checkout 会发生什么? | Daily Board 功能全部消失 |
| SeqraIOSTheme.swift 谁在管? | 仅 Nested Repo 追踪（1 commit），有本地未提交修改，Root 从未接触 |
