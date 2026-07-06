# Codex Handoff: iOS Daily Board Sort

## 1. 当前分支状态

- 分支：`feature/ios-daily-board-write`
- HEAD：`e60d0944 feat(ios): add pending daily placement mutations`
- 已提交：
  1. `8b208f6e` feat(server): add daily task placement write APIs
  2. `ac67d21d` feat(ios): add daily task placement creation
  3. `e60d0944` feat(ios): add pending daily placement mutations
- 工作区：**非 clean**，Codex 已接手并完成最小稳定实现：
  - `TodayScreen.swift` 使用 `ScrollView/LazyVStack + TodaySwipeableTaskRow`，支持长按拖拽排序、点击详情、自定义左滑移除。
  - `SyncService.swift` 修复 reorder flush：taskId 必须全部映射到 server placement.id 才 PATCH；映射失败会保留 pending 并报错。
  - `ContentView.swift` 修复推送提示：不再吞掉今日任务 flush 错误。

```bash
git diff --stat
# TodayScreen.swift                  — 自定义排序/左滑行
# SyncService.swift                  — reorder 全量映射 + 失败外抛
# ContentView.swift                  — 推送不再吞掉 daily flush 失败
# DailyPlacementMutationStore.swift  — 保留：reorder type + replaceReorder + taskId 匹配
```

## 2. 已完成并可依赖的能力

- **server**：POST 添加 / DELETE 软删除 / PATCH reorder 接口，已测试通过
- **iOS 添加**：AddToDailyBoardSheet → server POST，已提交
- **iOS pending mutation**：DailyPlacementMutationStore（JSON 文件），支持 add/remove/reorder
- **本地立显**：添加/移除立即更新 UI，离线保留
- **flush**：SyncService.flushPendingDailyMutations() → FIFO 推送到 server，reorder 需要完整 taskId→placement.id 映射
- **左滑移除**：今日页已从系统 `.swipeActions` 切为自定义 `TodaySwipeableTaskRow`，红色背景 + trash + “移除”
- **排序**：今日页长按卡片后拖拽重排，无「排序」按钮、无「完成」按钮、无 editMode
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

## 5. 已采用方案

采用自定义 `ScrollView/LazyVStack + TodaySwipeableTaskRow`：
- 不再依赖 `List` 的 editMode/onMove，也不使用 `onDrag/onDrop`。
- 每行用长按后拖拽，跨过其它行中点时立即更新 `todayItems`。
- 拖拽结束写入 `PendingDailyPlacementMutation(type: .reorder)`，`items.id` 使用 taskId，`sortOrder` 从 1 开始。
- 左滑删除使用自定义红色操作面，保留 `trash` 图标和“移除”文字。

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
- Codex 修复：删除重复 `case .reorder`，映射不完整时刷新 server placements 后重试，仍不完整则抛错且不清掉 reorder。

**TodayScreen.swift**：
- Codex 实现：`ScrollView/LazyVStack` 今日列表、自定义 `TodaySwipeableTaskRow`、长按拖拽排序、排序结束写 pending reorder。

**ContentView.swift**：
- Codex 修复：推送时 `flushPendingDailyMutations()` 不再使用 `try?`，今日任务同步失败会显示真实错误。

## 10. 验证记录

- `xcodebuild -project Seqra-iOS.xcodeproj -scheme Seqra-iOS -destination 'id=28D36254-E2F2-59E9-AED1-30942B44C034' -derivedDataPath ./build/DerivedData-device -allowProvisioningUpdates build`：通过。
- `xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 build/DerivedData-device/Build/Products/Debug-iphoneos/Seqra-iOS.app`：安装成功。
- 模拟器 generic build 受当前机器 CoreSimulator runtime 不可用影响，失败在 asset catalog，不是 Swift 编译错误。
