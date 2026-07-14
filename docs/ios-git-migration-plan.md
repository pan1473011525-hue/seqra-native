# iOS Git 边界迁移 — 执行计划

> 方案：A（Nested iOS Repo 吸收代码）
> 状态：**等待确认，不执行**

---

## 1. SharedModuleStore.swift 归属确认

| 维度 | 结果 |
|---|---|
| 文件路径 | `Seqra-iOS/Network/SharedModuleStore.swift` |
| 行数 | 16 |
| 类型 | Singleton（`SharedModuleStore.shared`） |
| 用途 | 缓存服务端模块列表，供模块筛选标签使用 |
| 依赖 | `ServerModuleDTO`（定义于 `SyncService.swift`） |
| 调用方 | `SyncService.swift` → `SharedModuleStore.shared.replaceAll(moduleDTOs)` |
| 判断 | ✅ **正式生产代码，属于 Daily Board 模块筛选功能，必须纳入迁移** |

---

## 2. 最终迁移文件清单

### 2.1 Nested Repo 接收方（`ios/Seqra-iOS` 内操作）

#### A 组：已追踪但有未暂存修改（3 个文件）

| # | 文件 | Nested HEAD 版本 | 磁盘版本（=Root HEAD） | 差异 |
|---|---|---|---|---|
| 1 | `Seqra-iOS/ContentView.swift` | 4024 行（5 commits） | 4120 行（12 commits） | +96 行 Daily Board UI 集成 |
| 2 | `Seqra-iOS/Network/SyncService.swift` | 366 行（2 commits） | 577 行（7 commits） | +211 行 DailyPlacement + Modules + 新方法 |
| 3 | `Seqra-iOS/SeqraIOSTheme.swift` | Nested HEAD | Nested HEAD + 本地改 | 调色板暗色值调整（仅 Nested 本地修改，Root 从未接触） |

#### B 组：未追踪的新文件（8 个文件）

| # | 文件 | 磁盘行数 | Root 历史 | 功能归属 |
|---|---|---|---|---|
| 4 | `Seqra-iOS/TodayScreen.swift` | 290 | 11 commits | Daily Board 主屏 |
| 5 | `Seqra-iOS/SummaryScreen.swift` | 439 | 3 commits | 摘要/统计 |
| 6 | `Seqra-iOS/SwipeActionRow.swift` | 138 | 1 commit | 滑动操作组件 |
| 7 | `Seqra-iOS/AddToDailyBoardSheet.swift` | 161 | 2 commits | 添加到 Daily Board |
| 8 | `Seqra-iOS/Models/DailyBoardModels.swift` | 55 | 1 commit | Daily Board 数据模型 |
| 9 | `Seqra-iOS/Network/DailyPlacementStore.swift` | 96 | 2 commits | 本地缓存 |
| 10 | `Seqra-iOS/Network/DailyPlacementMutationStore.swift` | 165 | 2 commits | 变更队列 |
| 11 | `Seqra-iOS/Network/SharedModuleStore.swift` | 16 | 0（Root 未追踪） | 模块筛选缓存 |

**合计：11 个文件将进入 Nested Repo 的 commit**

### 2.2 Root 移除方（`/Users/monarch/Documents/工作快速排期` 内操作）

| # | Root 追踪路径 | 备注 |
|---|---|---|
| 1 | `ios/Seqra-iOS/Seqra-iOS/ContentView.swift` | |
| 2 | `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift` | |
| 3 | `ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift` | |
| 4 | `ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift` | |
| 5 | `ios/Seqra-iOS/Seqra-iOS/SwipeActionRow.swift` | |
| 6 | `ios/Seqra-iOS/Seqra-iOS/AddToDailyBoardSheet.swift` | |
| 7 | `ios/Seqra-iOS/Seqra-iOS/Models/DailyBoardModels.swift` | |
| 8 | `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift` | |
| 9 | `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift` | |

**SeqraIOSTheme.swift 不需要从 Root 移除**（Root 从未追踪它）。

---

## 3. 完整迁移执行步骤

### Phase 0：备份 Tag

**执行位置**：Root 仓库 `/Users/monarch/Documents/工作快速排期`

```bash
# Step 0.1 — 在 Root 打备份 tag（记录迁移前状态）
git tag pre-ios-boundary-migration

# Step 0.2 — 在 Nested Repo 打备份 tag
cd ios/Seqra-iOS
git tag pre-ios-boundary-migration
cd ../..
```

**验证**：
- `git tag | grep pre-ios` 应显示两个 tag（Root 和 cd 到 Nested Repo 后执行）
- 注意：Nested Repo 的 tag 不会出现在 Root 的 tag 列表中

**回滚方式**：
```bash
# Root：直接检出 tag
git checkout pre-ios-boundary-migration
# 或 reset
git reset --hard pre-ios-boundary-migration

# Nested Repo：同样操作
cd ios/Seqra-iOS && git checkout pre-ios-boundary-migration
```

---

### Phase 1：Nested Repo 吸收代码

**执行位置**：`/Users/monarch/Documents/工作快速排期/ios/Seqra-iOS`

#### Step 1.1 — 确认当前状态

```bash
cd ios/Seqra-iOS
git status

# 预期输出：
#   modified:   Seqra-iOS/ContentView.swift
#   modified:   Seqra-iOS/Network/SyncService.swift
#   modified:   Seqra-iOS/SeqraIOSTheme.swift
#   Untracked:  8 files
```

#### Step 1.2 — Stage 所有变更（不分区，一次大 commit）

```bash
git add -A
```

#### Step 1.3 — 确认 stage 结果

```bash
git status
git diff --cached --stat

# 预期：11 files changed
```

#### Step 1.4 — 提交

```bash
git commit -m "feat(ios): absorb daily board feature from root history

Source: Root commits 1a107fb9..bf510a7d (18 commits)

Files migrated:
- ContentView.swift (+96 lines: Daily Board UI integration)
- SyncService.swift (+211 lines: DailyPlacement + Modules + new API)
- TodayScreen.swift (290 lines, new)
- SummaryScreen.swift (439 lines, new)
- SwipeActionRow.swift (138 lines, new)
- AddToDailyBoardSheet.swift (161 lines, new)
- DailyBoardModels.swift (55 lines, new)
- DailyPlacementStore.swift (96 lines, new)
- DailyPlacementMutationStore.swift (165 lines, new)
- SharedModuleStore.swift (16 lines, new)
- SeqraIOSTheme.swift (dark palette adjustments)

Root commits referenced:
  1a107fb9 feat(ios): add daily board placement model
  759be03d feat(ios): add today tab placeholder
  9f68c1fc feat(ios): add today screen shell
  c8fa1c18 feat(ios): sync and display daily board tasks
  8edd944f feat(ios): improve today task list experience
  fa5517d4 fix(ios): harden daily board read-only sync
  ab0f5f37 fix(ios): reuse TaskCard in today screen
  77acab62 feat(ios): add summary entry from today screen
  2140a760 feat(ios): add readonly summary statistics
  7e6e9b9e feat(ios): add summary copy actions
  ac67d21d feat(ios): add daily task placement creation
  e60d0944 feat(ios): add pending daily placement mutations
  eeadf522 chore(ios): prepare daily task reorder handoff
  d81834b1 chore(ios): finalize daily placement write sync
  e274bf59 fix(ios): polish UI — capsule spacing...
  8df027ab fix(ios): restore SwipeActionRow on Board/Todo screens
  59461147 fix(ios): smooth swipe action animations
  bf510a7d fix(ios): prevent deleted task resurrection from cache"
```

#### Step 1.5 — 验证 Nested Repo 状态

```bash
git status    # 应为 clean
git log --oneline -3

# 预期：
#   <new-sha> feat(ios): absorb daily board feature from root history
#   40f79ca Polish iOS theme and settings layout
#   a96b153 Polish iOS navigation motion and secondary pages
```

#### Step 1.6 — Push 到 origin

```bash
git push origin main
```

> ⚠️ **注意**：此步骤需要 GitHub 认证。如果 push 失败（如需要 SSH key），暂停并通知用户。

---

### Phase 2：Root 移除 iOS 源码追踪

**执行位置**：`/Users/monarch/Documents/工作快速排期`

#### Step 2.1 — 从 Git 索引移除（保留磁盘文件）

```bash
git rm --cached \
  ios/Seqra-iOS/Seqra-iOS/ContentView.swift \
  ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift \
  ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift \
  ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift \
  ios/Seqra-iOS/Seqra-iOS/SwipeActionRow.swift \
  ios/Seqra-iOS/Seqra-iOS/AddToDailyBoardSheet.swift \
  ios/Seqra-iOS/Seqra-iOS/Models/DailyBoardModels.swift \
  ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift \
  ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift
```

#### Step 2.2 — 验证移除结果

```bash
git status
# 预期：9 files staged as deleted

git ls-files | grep "^ios/"
# 预期：空（无输出）

ls ios/Seqra-iOS/Seqra-iOS/ContentView.swift
# 预期：文件仍然存在于磁盘（--cached 只移除索引不删文件）
```

#### Step 2.3 — 更新 .gitignore

在 `.gitignore` 末尾追加：

```gitignore
# iOS source code is managed by ios/Seqra-iOS/.git (nested repo).
# DO NOT git add swift/xcodeproj files under ios/Seqra-iOS/ from the root.
ios/Seqra-iOS/
```

```bash
echo "" >> .gitignore
echo "# iOS source code is managed by ios/Seqra-iOS/.git (nested repo)." >> .gitignore
echo "# DO NOT git add swift/xcodeproj files under ios/Seqra-iOS/ from the root." >> .gitignore
echo "ios/Seqra-iOS/" >> .gitignore
```

#### Step 2.4 — 提交

```bash
git add .gitignore
git commit -m "chore(root): delegate ios source tracking to ios/Seqra-iOS repo

Remove 9 swift files from Root tracking (retained on disk).
Add ios/Seqra-iOS/ to .gitignore.
iOS code now exclusively managed by the nested ios/Seqra-iOS repo.

See docs/ios-git-boundary-audit.md and docs/ios-git-migration-map.md"
```

#### Step 2.5 — Push

```bash
git push origin main
```

---

### Phase 3：.gitignore 规则验证

**执行位置**：`/Users/monarch/Documents/工作快速排期`

#### Step 3.1 — 确认 .gitignore 生效

```bash
# 尝试添加一个 iOS 文件（应该被忽略）
git add ios/Seqra-iOS/Seqra-iOS/ContentView.swift 2>&1
# 预期：The following paths are ignored by one of your .gitignore files
```

#### Step 3.2 — 确认 Root 干净

```bash
git ls-files | grep "^ios/"    # 应为空
git status                      # 应为 clean
```

#### Step 3.3 — 确认 Nested Repo 干净

```bash
cd ios/Seqra-iOS
git status                      # 应为 clean
git log --oneline -3            # 应包含新的 feat(ios) commit
cd ../..
```

---

### Phase 4：双仓验证

#### Step 4.1 — Root 验证清单

| 检查项 | 命令 | 预期结果 |
|---|---|---|
| 无 iOS 源码追踪 | `git ls-files \| grep "^ios/"` | 空 |
| .gitignore 含 ios/Seqra-iOS/ | `grep "ios/Seqra-iOS" .gitignore` | 匹配 |
| 备份 tag 存在 | `git tag \| grep pre-ios` | `pre-ios-boundary-migration` |
| 迁移 commit 存在 | `git log --oneline -1` | `chore(root): delegate ios source...` |
| 磁盘文件未被删除 | `ls ios/Seqra-iOS/Seqra-iOS/*.swift` | 列出所有 .swift 文件 |
| 跨平台文档完好 | `ls docs/` | 含 ios-git-boundary-audit.md, ios-git-migration-map.md |

#### Step 4.2 — Nested Repo 验证清单

| 检查项 | 命令 | 预期结果 |
|---|---|---|
| 工作区干净 | `cd ios/Seqra-iOS && git status` | clean |
| 迁移 commit 在历史 | `git log --oneline -1` | `feat(ios): absorb daily board...` |
| 备份 tag 存在 | `git tag \| grep pre-ios` | `pre-ios-boundary-migration` |
| 所有 17 个 .swift 已追踪 | `git ls-files \| grep "\.swift$" \| wc -l` | ≥ 17 |
| Xcode 工程完好 | `ls Seqra-iOS.xcodeproj` | 存在 |
| Assets 完好 | `ls Seqra-iOS/Assets.xcassets` | 存在 |

#### Step 4.3 — 功能完整性验证（手动）

| 检查项 | 方法 |
|---|---|
| ContentView.swift 含 Daily Board 代码 | 搜索 `TodayScreen(` 和 `isTodayDetailPresented` |
| SyncService.swift 含 DailyPlacement 解析 | 搜索 `daily_task_placements` 和 `DailyPlacementStore.shared` |
| SharedModuleStore 存在 | 搜索 `SharedModuleStore.shared` |
| TodayScreen 完整 | 确认 290 行文件存在 |
| Xcode 可编译 | 在 Xcode 中打开 `ios/Seqra-iOS/Seqra-iOS.xcodeproj` → Build |

---

## 4. 风险矩阵

| 风险 | 概率 | 影响 | 缓解 |
|---|---|---|---|
| Nested Repo push 失败（认证） | 中 | 低 | 可暂不 push，先完成 Phase 2 |
| `git rm --cached` 误删磁盘文件 | 极低 | 高 | `--cached` 不删文件；Phase 2.2 用 `ls` 验证 |
| .gitignore 规则不生效 | 低 | 中 | Phase 3.1 验证 `git add` 被拒绝 |
| Nested Repo 存在未发现的 untracked 文件 | 低 | 低 | `git add -A` 覆盖所有 |
| Root 的其他 iOS commit 历史未覆盖 | 极低 | 低 | 已对 18 个 commit 逐文件审计 |

---

## 5. 执行前确认清单

在开始执行前，请确认：

- [ ] 已阅读 `docs/ios-git-boundary-audit.md`
- [ ] 已阅读 `docs/ios-git-migration-map.md`
- [ ] 已阅读本文档
- [ ] SharedModuleStore.swift 纳入迁移 (✅ 已确认)
- [ ] 理解 Phase 0 备份 tag 的作用
- [ ] 理解 11 个文件将合并为 Nested Repo 的 1 个 commit
- [ ] 理解 Root 的 18 个细粒度 iOS commit 将不再在 Nested Repo 中逐条出现
- [ ] 确认可以执行 `git push`（GitHub 认证就绪）
