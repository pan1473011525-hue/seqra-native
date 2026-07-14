# Seqra iOS Feature & Sync Architecture Audit

## 审计范围与证据

- 审计对象：`ios/Seqra-iOS`
- iOS 当前分支：`main`
- iOS 当前 HEAD：`cfcb0ddd856dbd38ac386e165ca89193da4b7ce4`
- 审计日期：2026-07-13
- 目标：为 Android Phase 3 提供以 iOS 原生实现为真源的功能、数据和同步边界。
- 本轮只审计代码；未修改 iOS 或 Android 源码，未运行构建，未提交 commit。

关键证据文件：

- `ios/Seqra-iOS/Seqra-iOS/SeqraApp.swift`
- `ios/Seqra-iOS/Seqra-iOS/ContentView.swift`
- `ios/Seqra-iOS/Seqra-iOS/Models/TaskModels.swift`
- `ios/Seqra-iOS/Seqra-iOS/Models/DailyBoardModels.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/PairingService.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/PendingDeleteQueue.swift`
- `ios/Seqra-iOS/Seqra-iOS/Notifications/NotificationScheduler.swift`
- `ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift`
- `ios/Seqra-iOS/Seqra-iOS/SummaryScreen.swift`
- `ios/Seqra-iOS/Seqra-iOS/Scanner/QRScannerView.swift`

## 1. 项目架构

### 架构说明

iOS 是 SwiftUI + SwiftData 应用。`SeqraApp` 是 `@main` 入口，并通过
`.modelContainer(for: TaskItem.self)` 注册 SwiftData 模型。`ContentView` 是当前应用的
状态编排层：持有任务查询、当前 Tab、编辑/详情/扫码路由、配对状态、同步状态和冲突处理回调，
再把数据与动作传递给各页面和服务。

当前没有单独的跨页面 ViewModel 层；同步与配对主要由 `ContentView` 直接调用
`SyncService` / `PairingService`，本地持久化由 SwiftData、UserDefaults 和 JSON 文件存储组合完成。

### 页面结构

| 产品页面 | iOS 实现位置 | 入口/关键类型 |
|---|---|---|
| Dashboard / 看板 | `ContentView.swift` | `BoardScreen` |
| Today / 今日 | `TodayScreen.swift` | `TodayScreen` |
| Todo / 待办 | `ContentView.swift` | `TodoScreen` |
| Summary / 任务总结 | `SummaryScreen.swift` | `SummaryScreen` |
| Settings / 设置 | `ContentView.swift` | `SettingsScreen` |
| Task Detail | `ContentView.swift` | `TaskDetailView` |
| Task Editor | `ContentView.swift` | `TaskEditorView` |
| 回收站 | `ContentView.swift` | `RecycleBinScreen` |
| 同步冲突 | `ContentView.swift` | `ConflictResolutionScreen` |
| 通知设置 | `ContentView.swift` | `NotificationSettingsScreen` |
| QR 扫码 | `Scanner/QRScannerView.swift` | `QRScannerView` |

主 Tab 是 `AppTab.board / today / todo / settings`。Summary、详情、编辑、设置子页面通过
SwiftUI `NavigationStack`、sheet 或 navigation destination 进入。

### 核心模块

- UI：`ContentView.swift`、`TodayScreen.swift`、`SummaryScreen.swift`、`AddToDailyBoardSheet.swift`、`SwipeActionRow.swift`
- 任务模型：`Models/TaskModels.swift`
- 今日安排：`Models/DailyBoardModels.swift`、`Network/DailyPlacementStore.swift`
- 同步：`Network/SyncService.swift`
- 配对：`Network/PairingService.swift`、`Scanner/QRScannerView.swift`
- 本地队列：`PendingDeleteQueue`、`PendingUpdateQueue`、`PendingConflictQueue`
- 通知：`Notifications/NotificationScheduler.swift`
- 主题：`SeqraIOSTheme.swift`

## 2. 数据架构

### 存储技术审计

| 技术 | 当前用途 | 证据 |
|---|---|---|
| SwiftData | `TaskItem` 主任务持久化 | `TaskModels.swift` 的 `@Model`；`SeqraApp.swift` 注册 model container |
| SQLite | 未发现直接 SQLite/GRDB API 或手工数据库文件 | 审计范围内未找到 `SQLite`、`GRDB`、SQL 访问代码；SwiftData 的底层文件由框架管理 |
| CoreData | 未发现直接 CoreData API | 未找到 `NSPersistentContainer` 等调用 |
| JSON 文件 | DailyPlacement 快照与 DailyPlacement 待处理 mutation | `DailyPlacementStore.swift`、`DailyPlacementMutationStore.swift` 写入 Documents 目录 |
| UserDefaults | 配对 URL/device ID、删除 tombstone、更新队列、冲突队列、拉取缓存、通知设置 | `ContentView.swift`、`PendingDeleteQueue.swift`、`NotificationScheduler.swift` |
| Cache | 按 server URL 命名空间保存拉取的可见/删除任务快照 | `PulledTaskCache`，位于 `ContentView.swift` |
| File storage | Documents 下的 `seqra_daily_placements.json`、`seqra_daily_pending_mutations.json` | 两个 Store 的 `fileURL` 定义 |

### TaskItem 数据模型

`Models/TaskModels.swift` 中的 `TaskItem` 是 SwiftData `@Model` 类：

| 业务字段 | 实际字段 |
|---|---|
| id | `UUID id` |
| title | `String title` |
| status | `statusRaw` + `TaskStatus` 计算属性 |
| priority | `priorityRaw` + `TaskPriority` 计算属性 |
| module | `String module` |
| owner | `String owner` |
| dates | `Date startDate`、`Date dueDate` |
| color | `String noteColorRaw` |
| note | `String note` |
| deleted | `Date? deletedAt` |
| created | `Date createdAt` |
| updated | `Date updatedAt` |
| 排序 | `Double sortOrder` |

同步控制字段：

- `Int version`：任务版本号，编辑和删除时递增。
- `TaskSyncStatus syncStatusRaw`：`synced`、`pending_create`、`pending_update`、`pending_delete`、`conflict`。
- `String lastModifiedBy`：当前端标识，默认 iOS。
- `Date? lastSyncedAt`：最近一次成功同步时间。
- `String? conflictRemoteSnapshotJSON`：远端冲突快照 JSON。

因此 iOS 具有 soft delete、版本号、同步状态、最近同步时间和冲突快照；没有单独命名为
`revision` 或 `dirty flag` 的字段，dirty 语义由 `syncStatus` 与 `updatedAt > lastSyncedAt`
共同表达。

### DailyPlacement 数据模型

`DailyTaskPlacement` 不是 SwiftData `@Model`，而是 Codable 结构体，字段为：

- `id`、`date`、`taskId`、`sortOrder`
- `createdAt`、`updatedAt`、`deletedAt`

Today 的展示模型 `DailyTaskItem` 是运行时把 placement 与 `TaskItem` 解析后的组合，不是独立持久化任务。

## 3. 同步系统

### 同步入口

代码确认的入口如下：

1. Settings 中手动点击“拉取任务”调用 `ContentView.pullFromDesktop()`。
2. Settings 中手动点击“推送到电脑”调用 `pushToDesktop()` → `pushLocalChangesToDesktop()`。
3. App 启动时，`ContentView.onAppear` 会恢复拉取缓存；已配对且本地任务为空时调用
   `hydrateFromDesktopOnLaunchIfNeeded()` 拉取一次。
4. 切换到 Settings 时调用 `checkDesktopConnection()`；Settings 内有 8 秒 Timer 做健康检查。
5. Today 的 add/remove/reorder 先写本地 DailyPlacement mutation；推送任务时调用
   `SyncService.flushPendingDailyMutations()`。
6. 当前代码未发现通用的前后台 scene 生命周期同步钩子，也未发现后台定时 Pull/Push。

### Pull 流程

`SyncService.fetchTasks()`：

1. 从 UserDefaults 读取 `seqra.serverURL`。
2. GET `/api/v1/tasks?includeDeleted=1`。
3. 解码任务、`daily_task_placements` 和可选 `modules`。
4. 更新 `DailyPlacementStore` 与 `SharedModuleStore`；成功后由 `ContentView` 用
   `replaceLocalTasksFromDesktop` 替换本地可见任务/删除任务缓存。
5. 调度截止提醒刷新。

Pull 的用户语义是“桌面端作为可见数据源”；代码同时保留必要的本地草稿/本地编辑保护逻辑，
但 `replaceLocalTasksFromDesktop` 是显式的替换路径。

### Push 流程

`ContentView.pushLocalChangesToDesktop()`：

1. 读取 SwiftData 本地任务。
2. 合并 `PendingDeleteQueue`、`PendingUpdateQueue`。
3. `SyncService.pendingTasks` 过滤未同步或已修改任务。
4. POST `/api/v1/sync/push`，携带 tasks、`deviceId`、`userId`、`platform`。
5. 应用 accepted/rejected 结果；accepted 更新版本、同步时间和状态。
6. rejected 冲突写入远端快照并标记 `conflict`。
7. 再 flush DailyPlacement mutation，并刷新拉取缓存和通知。

### 状态模型

任务级状态真实存在于 `TaskSyncStatus`：

- `synced`
- `pending_create`
- `pending_update`
- `pending_delete`
- `conflict`

服务调用层的错误是 `SyncError.notConfigured`、`unreachable`、`serverError`、
`invalidResponse`、`dailyPlacementMappingPending`。iOS 没有一个单独的全局 `SyncState` 枚举；
进行中状态由 `ContentView` 的 `isPulling`、`isPushing`、`isCheckingConflicts` 表达，反馈由
`syncMessage` 表达。

### 冲突机制结论

当前 iOS **存在冲突处理机制**，不是“无冲突”。证据：

- `TaskItem.version`、`lastModifiedBy`、`conflictRemoteSnapshotJSON`。
- `SyncPushResponseDTO.accepted/rejected` 与 rejected 的 `clientVersion/serverVersion`。
- `SyncService.applyPushResult` 将版本冲突任务标记为 `.conflict` 并保存远端 `TaskConflictSnapshot`。
- `ContentView.applyDesktopConflictPreflight` 比较本地与远端版本、更新时间和字段内容，预先发现冲突。
- `PendingConflictQueue` 持久化冲突快照。
- `ConflictResolutionScreen` 显示手机/电脑差异，并提供“保留手机版本”和“保留电脑版本”。

冲突条件：同一任务存在本地未同步修改，且远端版本不低于本地版本并且主要同步字段不同；或服务端 Push 返回 version conflict/conflict。

保存方式：本地任务的 `conflictRemoteSnapshotJSON` 加 `PendingConflictQueue`，不是单独的 Conflict table。

解决方式：用户选择保留手机或电脑版本；保留手机版本会重新标记 pending update 并再次 Push，保留电脑版本会重新 Pull 指定任务并清除冲突队列。代码未显示自动按时间覆盖冲突。

UI：Settings 的“同步冲突”入口进入 `ConflictResolutionScreen`，包含总览、逐任务差异对比和批量/单项处理。

## 4. 多设备协同

设备身份：

- Pairing 响应返回 `deviceId`、`deviceName`、`pairedAt`。
- iOS 保存 `seqra.deviceId`；没有保存独立 session token 的代码证据。
- Push body 携带 `deviceId`、`userId = local_user`、`platform = ios`。

服务端识别字段通过 `ServerTaskDTO` 与 Push DTO 体现：`version`、`last_modified_by`、
`updated_at`、`deviceId`。iOS 本地会保留 `lastModifiedBy`、`version`、`lastSyncedAt`，所以多设备协同是
“共享任务版本 + 修改来源 + 客户端设备 ID”，不是基于账号登录的云端协作模型。

配对信息由 QR payload 中的 server、pairingCode、expiresAt 驱动；`PairingService` 向
`/api/v1/pairing/verify` 验证后保存 server URL 和 device ID。

## 5. 删除机制

删除不是立即物理删除：

1. `TaskItem.markDeleted()` 设置 `deletedAt`、更新时间、版本，并置为 `.pendingDelete`。
2. `PendingDeleteTombstone` 写入 UserDefaults 队列。
3. UI 从可见列表移除并进入 `RecycleBinScreen`。
4. Push 时以包含 `deleted_at`、`version`、修改来源的 tombstone 发送。
5. 接受后移除 pending delete；用户可以通过回收站恢复，恢复后变为 pending update。

未发现独立的“永久删除同步 API”；回收站恢复是已实现能力。

## 6. Daily / Today 系统

Today 不是简单的任务日期过滤，而是“任务本体 + 每日安排”。

- Task 本体保存 title、状态、日期等长期属性。
- `DailyTaskPlacement` 按 `date + taskId + sortOrder` 表示某天是否出现及其顺序。
- `DailyPlacementStore.effectivePlacements(for:)` 把服务端快照与本地 pending add/remove/reorder 叠加，提供离线可见结果。
- `TodayScreen` 以有效 placement 解析 `DailyTaskItem`；滑动移除和重排只改变 placement，不删除任务本体。
- `DailyPlacementMutationStore` 使用 FIFO mutation 队列；`SyncService.flushPendingDailyMutations()` 逐项发送，失败时停止本批次，成功项从队列移除。

因此 Android Phase 2 的 DailyPlacement 模型方向与 iOS 一致：任务本体和每日安排分离。Android 还额外显式记录 mutation state、retryCount、nextRetryAt；这是实现增强，不改变模型语义。

## 7. 备份与恢复

在本次审计的 iOS 源码中未找到自动备份、手动备份、导出、导入或数据库恢复入口。

已存在的是：

- Pull 后的任务快照缓存恢复：`PulledTaskCache`。
- 回收站任务恢复：`RecycleBinScreen` + `restoreDeleted`。

二者都不是完整数据备份/恢复系统；未发现覆盖式或合并式备份恢复策略。

## 8. Settings 能力

`SettingsScreen` 当前可见/可达能力：

### 已有

- 已配对电脑、server URL、连接状态。
- 手动拉取任务、推送到电脑。
- 重新配对/扫码入口。
- 同步冲突入口及解决页。
- 回收站及恢复。
- 外观设置：跟随系统/浅色/深色选择由 `ColorSchemeChoice` 和 UserDefaults 保存。
- 通知设置：同步结果提示、截止日期提醒、系统授权状态、已排提醒数量。
- 关于我们。

### 隐藏或非主入口

- 任务数据缓存、PendingDelete/PendingUpdate/PendingConflict 队列是内部能力，不是独立设置入口。
- Sync/冲突相关检查由 Settings `.task` 和手动冲突检查触发。

### 未实现或未发现

- 账号登录、云端账号管理。
- 自动备份/导入导出。
- 独立网络代理或服务器发现设置。

### 废弃

本次源代码中未发现能明确标注为废弃的 Settings 路由；未将“当前没有入口”误判为废弃实现。

## 9. 通知系统

iOS 已实现本地截止提醒，不是占位功能。

`NotificationScheduler`：

- 使用 `UNUserNotificationCenter`。
- `NotificationSettingsScreen` 提供“同步结果提示”和“截止日期提醒”设置。
- 开启截止提醒时请求 alert/badge/sound 权限。
- 对未删除、未完成任务按截止日期排序，最多安排 50 条。
- 默认在截止日 09:00 触发；如果当天 09:00 已过，则安排约 1 分钟后触发。
- 任务完成或删除时取消该任务提醒。
- Pull、任务保存、状态变更后刷新提醒。

当前代码没有发现“同步失败通知”独立调度；同步失败主要通过 Settings 的反馈文本显示。

## 10. iOS 功能入口审计

| 能力 | iOS 当前证据 | Android Phase 2 对照 |
|---|---|---|
| Dashboard 周期任务、搜索、排序、新建、完成筛选 | `ContentView.swift` → `BoardScreen` | 已有，生产路由已接入 |
| Todo deadline 分组与排序 | `ContentView.swift` → `TodoScreen` | 已有 |
| Today 每日安排、添加、滑动移除、重排 | `TodayScreen.swift` + DailyPlacement stores | 已有 DailyPlacement、添加、滑动移除、重排 |
| Summary 周/月/季度/年、统计、任务分组、复制 | `SummaryScreen.swift` | 已有 Summary、横向统计与复制栏 |
| Settings 配对、Pull/Push、连接状态 | `ContentView.swift` → `SettingsScreen` | 已有 QR、Pull/Push、ConnectionState |
| Task Detail 2 列信息、状态调整、删除/编辑入口 | `ContentView.swift` → `TaskDetailView` | 已有 TaskDetail 与状态调整 |
| Task Editor | `ContentView.swift` → `TaskEditorView` | 已有 TaskEditor |
| 回收站恢复 | `RecycleBinScreen` | Android 有回收站路由与恢复 |
| 同步冲突检查、差异对比、双端选择 | `ConflictResolutionScreen` | Android 有 `CONFLICT` 状态数据，但当前生产 UI 未发现对应的 iOS 等价冲突解决页 |
| 外观设置 | `ColorSchemeChoice`、`SettingsThemeRow` | Android Settings 目前是跟随系统提示，完整主题设置为未实现/占位 |
| 截止日期本地提醒 | `NotificationScheduler`、`NotificationSettingsScreen` | Android 有通知基础设施，但 Phase 2 设置入口和 iOS 等价提醒配置未完成 |
| QR 配对 | `QRScannerView` + `PairingService` | 已有 QR scanner、payload 校验、profile 保存 |

## 11. iOS 能力与 Android Phase 2 状态矩阵

| 能力 | iOS | Android Phase 2 | 分类/差异 |
|---|---|---|---|
| 主任务 CRUD | SwiftData + `ContentView` | `SeqraViewModel` + `TaskRepository` | 已一致，存储实现不同 |
| Soft delete / 回收站恢复 | `deletedAt` + `PendingDeleteQueue` + `RecycleBinScreen` | `deletedAt` + repository/recycle bin | 已一致 |
| Task version / sync status | `version`、`TaskSyncStatus` | `version`、`TaskSyncStatus` | 已一致 |
| Pull / Push | `SyncService` | `SeqraApiClient` + `TaskRepository` | 已一致，状态编排方式不同 |
| DailyPlacement | JSON store + FIFO mutation | DataStore snapshot + mutation reducer/queue | 已一致，Android 增加 retry 状态 |
| 连接状态 | 健康检查 + `isDesktopConnected` | `ConnectionStateMachine` 六态 | 部分一致；Android 状态模型更显式 |
| QR 配对 | QR JSON + verify API + UserDefaults | `PairingPayloadParser` + CameraX/ML Kit + profile codec | 已一致 |
| 多设备来源字段 | `deviceId`、`lastModifiedBy`、version | device/profile + task source/version | 部分一致，需继续核对服务端字段语义 |
| 版本冲突检测 | 有 preflight、server rejection 检测 | 有 `CONFLICT` 状态与 rejected 映射 | 部分一致；Android 未见完整冲突快照/差异解决 UI |
| 冲突解决 | 保留手机/电脑、差异面板、批量处理 | 当前未发现生产等价入口 | 缺失 |
| 主题设置 | 已有浅色/深色/跟随系统选择 | Phase 2 为占位/未完成 | 缺失 |
| 通知设置 | 同步提示 + 截止提醒配置 | Phase 2 为占位/未完成 | 缺失 |
| 备份导入导出 | 未发现 | 未发现 | 两端均缺失，不是 Android 偏差 |
| Summary 复制 | 汇报文本、表格 | 已有复制操作栏 | 已一致 |
| Liquid/Flat Glass 底栏 | iOS 原生浮动 tab/action bar | Android Seqra Liquid Bar | 已对齐产品结构；动画参数仍需以 iOS 继续校准 |

本矩阵没有证据表明 Android “错误理解”任务本体、DailyPlacement、soft delete 或 QR 配对；主要问题是 iOS 已有的冲突解决、外观设置、通知设置尚未达到同等功能深度。

## 12. Android Phase 3 路线建议

### P0：必须补齐

1. **同步冲突闭环**：把 Android `TaskSyncStatus.CONFLICT` 从数据状态推进到可用 UI；增加远端快照/本地快照差异展示、逐条或批量选择保留手机/电脑版本，并保证选择后的再次 Push/Pull 与 iOS 语义一致。
2. **协议与版本语义对齐**：以 iOS `version`、`lastModifiedBy`、`updatedAt`、rejected response 的行为为契约，补齐 Android 冲突快照和解决后的队列清理规则。

### P1：重要增强

1. **外观设置**：实现 Android Settings 的跟随系统、浅色、深色选择，并与 Seqra 组件 token/Flat Glass 的 light-dark 语义统一。
2. **通知能力**：补齐截止日期提醒配置、权限状态、任务完成/删除时取消和 Pull/编辑后的刷新；同步结果提示是否需要本地通知应先与 iOS 产品规则确认，因为 iOS 当前代码只明确实现了 deadline scheduler。
3. **多设备 profile 语义**：继续核对 Android `PairedServerProfile` 与 iOS `deviceId/serverURL/pairedAt` 的跨端字段一致性，尤其是切换 profile 后缓存和 pending mutation 的隔离。
4. **生命周期同步策略**：iOS 当前有启动 hydrate、Settings 健康检查和手动 Pull/Push，但没有通用后台同步；Android Phase 3 应先定义共同策略，不要自行加入与 iOS 不一致的后台同步。

### P2：优化与技术债

1. 统一 Android 冲突/同步页面的 Seqra 视觉组件，移除可见的 Material 默认行为容器。
2. 补齐跨端测试矩阵：版本冲突、删除与恢复、DailyPlacement reorder、profile 切换、断网重试。
3. 评估两端备份/导入导出需求；当前 iOS 本身没有正式实现，不能把它当作 Android 已缺失的 Phase 2 功能。
4. 清理 Android 旧配对 dialog/legacy 入口，但需在确认不再被生产路由引用后单独处理。

## 最终结论

1. **iOS 架构**：SwiftUI + SwiftData；`ContentView` 负责应用级状态编排，服务层负责配对和 HTTP 同步，DailyPlacement 与 pending mutation 使用独立 JSON 文件，队列/缓存/设置使用 UserDefaults。
2. **同步机制**：支持手动 Pull/Push、启动 hydrate、连接健康检查、DailyPlacement add/remove/reorder 队列；任务拥有版本、来源、同步状态和最近同步时间。
3. **冲突结论**：当前 iOS 已有真实冲突机制，包括 preflight、服务端拒绝识别、远端快照、差异页和用户选择解决；Android Phase 3 的最高优先级是补齐这一闭环。
4. **Android 差异**：Android Phase 2 已覆盖任务闭环、DailyPlacement、QR 配对、基本连接状态和同步；相对 iOS 仍缺少冲突解决 UI/快照语义、可用的主题设置和通知设置深度。
5. **Phase 3 方向**：先完成同步冲突闭环，再做主题与通知，随后做多设备语义和跨端回归；不应先扩展新的业务页面或重新设计任务模型。

