# Codex Handoff: iOS Daily Board Sort

## 1. 当前分支状态

- 分支：`feature/ios-daily-board-write`
- HEAD：`e60d0944 feat(ios): add pending daily placement mutations`
- 已提交：
  1. `8b208f6e` feat(server): add daily task placement write APIs
  2. `ac67d21d` feat(ios): add daily task placement creation
  3. `e60d0944` feat(ios): add pending daily placement mutations
- 工作区：**非 clean**，3 个文件 modified（排序实验残留，已回退 TodayScreen，保留 MutationStore + SyncService 的正确改进）

```bash
git diff --stat
# DailyPlacementMutationStore.swift  — 保留：reorder type + replaceReorder + taskId 匹配
# SyncService.swift                  — 保留：flush reorder + taskId→placementId 映射
# TodayScreen.swift                  — 已 git checkout 回退
```

## 2. 已完成并可依赖的能力

- **server**：POST 添加 / DELETE 软删除 / PATCH reorder 接口，已测试通过
- **iOS 添加**：AddToDailyBoardSheet → server POST，已提交
- **iOS pending mutation**：DailyPlacementMutationStore（JSON 文件），支持 add/remove/reorder
- **本地立显**：添加/移除立即更新 UI，离线保留
- **flush**：SyncService.flushPendingDailyMutations() → FIFO 推送到 server
- **左滑移除**：`.swipeActions(edge: .trailing)` + `trash` + `.tint(.red)`，对齐主界面样式
- **任务总结**：SummaryScreen 完整功能，不应改动

## 3. 当前排序需求

**产品要求**：
- 不显示「排序」按钮
- 不显示「完成」按钮
- 不使用 editMode 排序模式
- 默认卡片可点击详情
- 默认卡片可左滑移除
- 目标：长按拖拽排序
- 排序本地立即变化
- 排序写入 pending reorder
- 重启后排序保留
- 联网后同步到 Mac
- 添加后立即排序再推送，Mac 顺序必须一致

## 4. 已尝试失败方案

### 方案 A：List + editMode + onMove
- 结果：需要「排序/完成」按钮，editMode 会破坏左滑删除
- 产品不接受

### 方案 B：List + onDrag/onDrop + DropDelegate
- 结果：长按能拖出半透明预览，但 `dropEntered` 没有稳定改变数组顺序
- 实测无法排序

### 方案 C：List + onInsert
- 结果：改后直接无法拖拽

## 5. 推荐给 Codex 的方向

### 方向 1（推荐）：自定义 ScrollView/LazyVStack + 自定义 SwipeableRow
- 优点：完全可控，可同时支持长按拖拽和左滑移除
- 缺点：需自实现左滑删除视觉（必须对齐主界面 `.swipeActions` 样式：红色背景 + trash 图标 + "移除"文字）
- 可参考主界面 ContentView.swift 中 BoardScreen 的 `.swipeActions` 样式

### 方向 2：第三方/系统兼容的长按拖拽方案
- 保留 List + swipeActions
- 寻找不必 editMode 即可触发的拖拽方案

### 方向 3：接受隐式长按入口
- 不显示按钮
- 长按后进入局部拖拽态
- 不使用全局 editMode

**重要提醒**：如果无法稳定同时实现"系统左滑删除 + 默认长按拖拽排序"，必须先汇报技术限制，不要硬写半成品。

## 6. pending reorder 数据要求（已实现，在 MutationStore 和 SyncService 中）

- pending reorder 保存 **taskId 顺序**（不是 placement id）
- 不要依赖 local placement id
- flush 时根据 server active placements 建立 `taskId → placement.id` 映射
- PATCH body 发 server placement id + sort_order
- 如果 taskId 还没有 server placement，reorder 不得清除
- add 成功后 fetch，再尝试 reorder
- 不得出现"新增成功但排序没同步却提示全部成功"

## 7. 关键文件

```
ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift                    — 排序 UI 在此
ios/Seqra-iOS/Seqra-iOS/AddToDailyBoardSheet.swift           — 添加 sheet
ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift    — server placements 缓存
ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift — pending mutations
ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift            — 网络 + flush
ios/Seqra-iOS/Seqra-iOS/Models/DailyBoardModels.swift        — DailyTaskPlacement struct
server/src/routes/api.js                                     — server 写接口
server/src/schema.js                                         — 表结构
```

## 8. 不允许 Codex 改的东西

- 不改 Mac UI
- 不改 server 接口（除非确认 reorder 接口 bug）
- 不改 DB schema
- 不改 DailyTaskPlacement 为 SwiftData @Model
- 不破坏任务总结
- 不恢复右上角 xmark
- 不恢复一直显示的排序按钮
- 不恢复完成按钮
- 不做账号/冲突/WebSocket
- 不自动 commit

## 9. 当前未提交改动说明

**DailyPlacementMutationStore.swift** — 保留（正确改进）：
- 新增 `case reorder`
- 新增 `ReorderItem` struct
- 新增 `replaceReorder()` 方法（同日期只保留最新 reorder）
- `effectivePlacements` 按 taskId 应用 reorder 顺序

**SyncService.swift** — 保留（正确改进）：
- `flushPendingDailyMutations` 增加 `case .reorder`
- reorder flush 时 taskId → server placement.id 映射
- 新增 `patchDailyPlacementReorder` 方法
- `cleanupStaleMutations` 增加 `case .reorder: break`

**TodayScreen.swift** — 已回退到 e60d0944 版本（无排序 UI）
