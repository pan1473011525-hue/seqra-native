# Android Phase 3.1 Sync Conflict Design Spec

## 文档目的与边界

本规格是 Android Phase 3.1 的设计依据，不是实现提交。

- 产品真源：iOS 原生同步实现。
- 参考：`docs/ios-feature-sync-architecture-audit.md`。
- Android 基线：Phase 2 已完成并冻结；统一开发基线为 `main`，HEAD 为 `6a3bd122`（`docs(android): add phase3 sync conflict design spec`）。
- 本轮只定义本地冲突快照、队列、检测映射、UI 和解决流程。

禁止本阶段修改：Android/iOS 业务代码、Server、API、数据库 schema、同步字段、JSON wire format、DailyPlacement 语义和既有连接/同步状态机。

## 1. Android Phase 2 同步基线

Android Phase 2 已有以下能力，Phase 3.1 在其上增量补齐冲突闭环，不重构现有同步：

- Pull：`TaskRepository.pullTasks()` → `SeqraApiClient`。
- Push：`TaskRepository.pushTasks()` → `SeqraApiClient`。
- `ConnectionState`：`UNCONFIGURED`、`IDLE`、`CHECKING`、`CONNECTED`、`DISCONNECTED`、`ERROR`。
- `SyncState`：`IDLE`、`PULLING`、`PUSHING`、`SUCCESS`、`FAILED`。
- DailyPlacement 的 add/remove/reorder mutation queue。
- DataStore 中的任务快照、DailyPlacement 快照、配对 profile 和 pending mutation。
- DailyPlacement 失败状态、`retryCount`、`nextRetryAtEpochMs` 与手动重试。
- 任务状态 `TaskSyncStatus.CONFLICT` 已存在。

关键当前路径：

- `android/app/src/main/java/com/seqra/mobile/data/model/TaskModels.kt`
- `android/app/src/main/java/com/seqra/mobile/data/model/ConnectionState.kt`
- `android/app/src/main/java/com/seqra/mobile/data/model/DailyPlacementMutations.kt`
- `android/app/src/main/java/com/seqra/mobile/data/repository/TaskRepository.kt`
- `android/app/src/main/java/com/seqra/mobile/data/remote/SeqraApiClient.kt`
- `android/app/src/main/java/com/seqra/mobile/data/local/SettingsDataStore.kt`
- `android/app/src/main/java/com/seqra/mobile/viewmodel/SeqraViewModel.kt`
- `android/app/src/main/java/com/seqra/mobile/ui/settings/SettingsScreen.kt`

Phase 3.1 的原则是：冲突是 Task Sync 的子状态，不是新的任务业务状态；不改变 Pull、Push、DailyPlacement、Pairing 或 ConnectionState 的既有职责。

## 2. iOS 冲突机制真源

依据 `docs/ios-feature-sync-architecture-audit.md` 和 iOS 源码，冲突相关语义如下：

### TaskItem 同步字段

| 字段 | 语义 |
|---|---|
| `version` | 任务版本号 |
| `syncStatus` | `synced`、`pending_create`、`pending_update`、`pending_delete`、`conflict` |
| `lastModifiedBy` | 最近修改来源设备/端 |
| `lastSyncedAt` | 最近成功同步时间 |
| `conflictRemoteSnapshotJSON` | 冲突时保存的远端任务快照 |

iOS 使用 `TaskConflictSnapshot` 保存远端冲突内容，并由 `PendingConflictQueue` 保持冲突在 App 重启后仍可处理。

### 冲突来源

冲突可由以下两条路径产生：

1. 本地存在未同步修改，Pull 或冲突预检查发现远端版本已变化。
2. Push 返回 rejected 项，且 reason/status 为 `version_conflict` 或 `conflict`，或响应同时带有 client/server version。

### iOS 用户流程

`SettingsScreen` 的“同步冲突”入口进入 `ConflictResolutionScreen`，页面显示手机与电脑的字段差异，并允许：

- 保留手机版本。
- 保留电脑版本。

Android Phase 3.1 应复刻这一数据语义和用户意图，不复制 SwiftUI 的具体布局实现。

## 3. Android Phase 2 差距

| 能力 | iOS | Android Phase 2 | 差距 |
|---|---|---|---|
| Conflict 状态 | `TaskSyncStatus.conflict` | `TaskSyncStatus.CONFLICT` | 已有，枚举命名不同 |
| 服务端 rejected 冲突识别 | `SyncPushResponseDTO.rejected` + reason/status/version | `SeqraApiClient` / `TaskRepository` 已能把 rejected 映射为冲突状态 | 需要保留远端响应内容 |
| Remote snapshot 保存 | `TaskConflictSnapshot` + `conflictRemoteSnapshotJSON` | 未有等价的远端快照持久化模型 | 缺失 |
| Pending conflict queue | `PendingConflictQueue` | 现有 pending mutation queue 主要服务 DailyPlacement，不应复用 | 缺失 |
| Pull 预检查 | `applyDesktopConflictPreflight` | 当前有 Pull/Push 基础流程，未有 iOS 等价的本地/远端字段差异预检查 | 缺失 |
| 冲突列表 UI | `ConflictResolutionScreen` | 当前 Settings 未有生产冲突列表入口 | 缺失 |
| 差异对比 | 手机/电脑字段对照 | 未有等价功能 | 缺失 |
| 保留手机版本 | 标记 pending update 后再次 Push | 现有普通任务 Push 可复用，但未有冲突解决动作封装 | 缺失 |
| 保留电脑版本 | 应用远端快照/拉取结果并清理冲突 | 当前 Pull 能力存在，但未有按冲突任务解决和清理流程 | 缺失 |
| Server 协议 | 不增加冲突专用 wire 字段 | Phase 2 已有 version/rejected 语义 | 保持不变 |

结论：Android 已有 `CONFLICT` 状态，但尚未形成“检测 → 保存 → 展示 → 用户选择 → 重新同步 → 清理”的闭环。

## 4. Phase 3.1 本地冲突快照设计

### 4.1 设计目标

新增 Android 本地设计对象 `TaskConflictSnapshot`。它是冲突处理缓存，不是 Server schema，不加入 Push/Pull 的 JSON wire format，也不改变 `SeqraTask` 的既有字段。

推荐实现为 Kotlin `@Serializable`/Codec 可持久化数据类，实际落盘复用 Android 现有 DataStore 机制；不得把它写进 DailyPlacement mutation JSON。

### 4.2 字段

| 字段 | 类型建议 | 说明 |
|---|---|---|
| `id` | `String` | 冲突记录 ID；建议稳定使用 `serverUrl + taskId` 的冲突记录键或 UUID，具体实现需保证幂等 upsert |
| `taskId` | `String` | 对应任务 ID，主关联键 |
| `localVersion` | `Int` | 冲突被记录时手机侧版本 |
| `remoteVersion` | `Int?` | 服务端响应或 Pull 看到的远端版本；响应缺失时允许为空 |
| `localUpdatedAt` | `String?` | 手机侧任务更新时间，沿用现有 ISO 时间格式 |
| `remoteUpdatedAt` | `String?` | 远端任务更新时间 |
| `localTaskSnapshot` | `SeqraTaskSnapshot` | 冲突发生时的手机字段快照，不直接引用可变 UI 对象 |
| `remoteTaskSnapshot` | `SeqraTaskSnapshot?` | 远端字段快照；服务端未返回完整 task 时允许为空，UI 必须显示“远端内容暂不可用” |
| `remoteDevice` | `String?` | 映射 `last_modified_by` 或服务端响应中可获得的远端修改来源 |
| `createdAt` | `String` | 冲突记录创建时间 |

`SeqraTaskSnapshot` 至少覆盖 iOS `TaskConflictSnapshot` 的可比较业务字段：title、module、owner、priority、status、noteColor、note、startDate、dueDate、updatedAt、deletedAt、version、lastModifiedBy。字段应从现有 `SeqraTask` 映射，不能引入新的 Server 字段。

### 4.3 为什么需要这些字段

- `taskId` 使 UI、ViewModel、Repository 能定位原任务。
- local/remote version 与 updatedAt 支持解释冲突来源，并避免以 UI 当前值覆盖历史证据。
- 双侧 snapshot 支持 iOS 风格逐字段差异展示；只保存一个版本无法让用户作出可审计选择。
- `remoteDevice` 让用户知道电脑版本来自哪个修改来源；如果现有响应没有该值，显示未知，不猜测。
- `createdAt` 支持排序和过期清理策略。
- 完整快照允许 App 重启、断网或离开详情页后继续解决。

### 4.4 一致性规则

- 同一 `serverUrl + taskId` 只保留一条活动冲突记录；新的远端快照使用 upsert 更新，不产生重复卡片。
- 不删除或覆盖原 `SeqraTask` 的正常业务字段，直到用户明确选择解决方式。
- 记录快照时不递增任务版本；版本递增仍由既有任务编辑/同步规则负责。
- 远端快照为空时仍可记录冲突状态，但不得伪造远端字段。

## 5. PendingConflictQueue 设计

### 5.1 独立队列

新增概念 `PendingConflictQueue`，与现有 `PendingDailyPlacementMutation` 队列严格分离：

- DailyPlacement queue：描述某日任务安排的 add/remove/reorder。
- Task pending mutation：描述任务创建、编辑、删除待 Push。
- Conflict queue：描述一次需要用户决策的本地/远端版本冲突。

三者不能共用一个 mutation 类型、同一个 retryCount 语义或同一个 JSON 数组。

### 5.2 持久化要求

- App 重启不丢失。
- 按 normalized Server URL 隔离，切换配对 profile 不显示其他服务器的冲突。
- 支持多个冲突任务。
- `upsert(taskId)` 幂等。
- 解决成功后删除对应记录。
- 解决失败时保留记录和原 snapshot，供用户重试。
- 未连接服务器时允许展示已缓存冲突，但不执行需要网络的解决操作。

### 5.3 推荐本地接口

仅作为设计契约，不是本阶段代码：

```text
load(serverUrl): List<TaskConflictSnapshot>
upsert(serverUrl, snapshot)
remove(serverUrl, taskId)
removeAll(serverUrl, taskIds)
clear(serverUrl)
```

存储可复用 `SettingsDataStore` 的 DataStore provider 和现有 codec 模式，但 key 必须独立，例如 `conflict_snapshots_<normalizedServerUrl>`；不得改变现有任务快照或 DailyPlacement key。

## 6. 冲突检测映射

### 6.1 Push rejected 映射

当现有 `SeqraApiClient` 返回 rejected task：

1. 使用现有 reason/status/clientVersion/serverVersion 识别 version conflict。
2. 保留现有 `TaskSyncStatus.CONFLICT` 映射。
3. 若 response 携带完整 remote task，构造 `remoteTaskSnapshot`；否则先保存版本和本地快照，标记远端内容待补齐。
4. 将任务与 snapshot 按当前 server URL upsert 到 `PendingConflictQueue`。
5. 不把冲突当作普通 Push 失败，不自动覆盖本地或远端。

### 6.2 Pull / preflight 映射

在 Pull 或用户打开“同步冲突”页时，可用已拉取的远端任务与本地 pending task 做预检查：

- 本地任务存在未同步修改，且远端版本不低于本地版本，并且同步字段有差异：记录冲突。
- 本地为 `PENDING_CREATE`：不能仅因远端缺失而标记冲突。
- 本地为 `PENDING_DELETE` 且远端仍可见：必须沿用现有删除/版本语义，不能静默恢复或删除。
- 任务字段相同：不创建冲突记录。
- 远端重复 task ID：保持现有错误/诊断行为，不创建多个冲突卡片。

预检查不能改变当前 Pull 的整体语义，也不能在后台静默替用户选择版本。

## 7. Conflict Resolution 流程

### 7.1 保留手机版本

目标：让当前本地内容成为待同步修改，再走已有 Push 协议。

```text
用户选择“保留手机版本”
        ↓
读取 localTaskSnapshot / 当前本地任务
        ↓
清除该任务的 conflictRemoteSnapshot 展示状态
        ↓
通过现有任务更新路径生成 pending update
        ↓
保留当前 TaskSyncStatus 的 pending update 语义
        ↓
删除/暂挂 PendingConflictQueue 记录
        ↓
调用现有 Push
        ↓
Server accepted：应用既有 accepted 结果并删除冲突记录
Server rejected：恢复/更新新的 remote snapshot，继续保持 conflict
```

约束：

- 不新增冲突专用 API。
- 不手工改写 Server version。
- 不在 UI 层直接构造 wire JSON。
- 版本递增、updatedAt、lastModifiedBy 和 pending update 必须复用现有 Repository/ViewModel 规则。
- 在 Push 成功前不能把 UI 显示为已同步。

### 7.2 保留电脑版本

目标：采用冲突记录中的远端版本，清除本地冲突待决状态。

```text
用户选择“保留电脑版本”
        ↓
优先使用 remoteTaskSnapshot；缺失时通过现有 Pull 获取远端任务
        ↓
将远端任务应用到本地任务
        ↓
同步 status 恢复为既有 synced 语义
        ↓
更新 version / updatedAt / lastModifiedBy / lastSyncedAt 为服务端内容
        ↓
清除该任务 PendingConflictQueue 记录
        ↓
刷新本地任务缓存与页面
```

约束：

- 远端快照为空且服务器不可达时，不执行覆盖；保留冲突记录。
- 不通过普通“删除再创建”模拟解决。
- DailyPlacement 不因解决 Task 冲突而改变；只有现有 Pull 返回的 placement 更新才可更新 placement cache。

## 8. Android UI 设计映射

### 8.1 Settings 入口

在现有 Settings → “任务同步” section 增加“同步冲突” row：

- 图标、标题、副标题和状态 pill 复用 `SeqraSettingsRow`。
- 无冲突时显示“无”；有冲突时显示数量，例如“2 项”。
- 点击后进入冲突列表页面。
- Pairing、Pull、Push、DailyPlacement retry 行为不改变。

### 8.2 冲突列表页

对应 iOS `ConflictResolutionScreen`，Android 仅用现有 Seqra 组件实现：

- 页面标题：同步冲突。
- 空状态：复用 `SeqraEmptyState`，显示“暂无同步冲突”。
- 每项显示 TaskCard 或 SeqraSurface 风格的任务摘要。
- 显示冲突原因/版本信息：手机版本、电脑版本、修改来源（未知则明确显示未知）。
- 支持单项处理；如产品确认需要，可提供批量“保留手机版本/保留电脑版本”。

### 8.3 差异详情

每个字段左右对比：

| 左侧 | 右侧 |
|---|---|
| 手机版本 | 电脑版本 |
| local snapshot | remote snapshot |

建议首批比较：标题、模块、负责人、优先级、状态、开始日期、截止日期、卡片颜色、便签。

视觉约束：

- 使用 Flat Glass / `SeqraSurface` / `SeqraCapsuleButton` / `SeqraEmptyState`。
- 禁止新增 Material Card、默认 Button、默认 Chip 作为最终视觉。
- 不改变主四 Tab、Liquid Bar、TaskCard 全局设计。
- 弹窗、底栏、手势 inset 与现有 Android 组件规则一致。

### 8.4 操作反馈

- 选择手机版本后显示“正在同步到电脑”，成功后显示已同步，失败后保留冲突。
- 选择电脑版本后显示“已采用电脑版本”；若 Pull 失败，保留冲突并显示错误。
- 解决过程中禁止重复点击，避免重复 Push。
- 页面返回、旋转和 App 重启后，队列状态必须可恢复。

## 9. 与现有系统的关系

| 系统 | 影响 |
|---|---|
| Task CRUD | 不改变创建、编辑、删除入口；解决动作调用现有任务更新语义 |
| DailyPlacement | 不改变任务安排模型、队列、排序或 retry |
| Pairing | 只读取 active server/profile 做队列隔离，不改变 QR/PairingPayload/Profile 流程 |
| ConnectionState | 网络不可用时阻止在线解决，状态机本身不扩展新状态 |
| SyncState | 复用现有 Pull/Push 状态；Conflict 是 Task 子状态，不新增全局 SyncState |
| Server | 不改 API、数据库、字段和版本规则 |
| Task schema | 不新增持久化任务字段；snapshot 是本地冲突缓存 |
| Material residue | 新增 UI 必须通过 Seqra wrapper，不能引入默认 Material 外观 |

## 10. 开发拆分计划

### Phase 3.1.1 — Conflict snapshot model

- 定义 `TaskConflictSnapshot` 和 `SeqraTaskSnapshot` 的 Kotlin 数据结构。
- 完成现有 `SeqraTask` ↔ snapshot 映射。
- 明确缺失 remote snapshot 时的 nullable 行为。

### Phase 3.1.2 — Conflict queue persistence

- 增加独立 DataStore key/codec。
- 实现 server URL 隔离、upsert、多条记录、remove/clear。
- 增加 App 重启和 profile 切换测试。

### Phase 3.1.3 — Conflict detection mapping

- 映射 Push rejected 到 `CONFLICT` + snapshot。
- 增加 Pull/preflight 版本与字段比较。
- 覆盖 pending create、pending delete、相同内容、重复 ID 场景。

### Phase 3.1.4 — Conflict UI

- Settings “同步冲突”入口。
- 冲突列表、空状态、差异详情。
- 复用 Seqra Flat Glass 组件，完成手机/平板响应式布局。

### Phase 3.1.5 — Resolution workflow

- 保留手机版本 → 现有 pending update → 现有 Push。
- 保留电脑版本 → 远端 snapshot/Pull → 应用并清理冲突。
- 处理成功、失败、重复点击、断网、旋转和重启。

## 11. 验证设计

本规格不运行构建。实现阶段必须至少覆盖：

- 本地修改 + 远端更新 → 产生冲突。
- Push version conflict → 保存 remote snapshot。
- 多个冲突任务同时存在。
- App 重启后冲突仍存在。
- 切换 server profile 后冲突隔离。
- 保留手机版本成功 Push 后清除冲突。
- 保留手机版本再次 rejected 后更新冲突快照。
- 保留电脑版本成功应用远端内容并清除冲突。
- 远端快照缺失或服务器离线时不覆盖本地。
- DailyPlacement pending/retry 不受影响。
- `ConnectionState`、`SyncState` 转换保持现有规则。
- 手机和平板差异 UI 不溢出，所有新操作点击热区不少于 48dp。

## 12. 风险与禁止事项

1. 不要重新设计同步协议。
2. 不要增加 Server 字段或冲突专用 API。
3. 不要修改 Task 版本规则；解决流程必须复用现有 Repository/ViewModel 语义。
4. 不要把 Conflict 当作普通 TaskStatus；它是 Task Sync 子状态。
5. 不要把 PendingConflictQueue 与 PendingDailyPlacementMutation 或普通 Pending Task Mutation 混合。
6. 不要影响已完成 DailyPlacement、QR 配对、ConnectionState 和 SyncState。
7. 不要在 remote snapshot 缺失时猜测电脑内容。
8. 不要自动采用时间优先、本地优先或 Server 优先；必须由用户明确选择。
9. 不要为了新增冲突页面重新设计主导航、Liquid Bar 或 TaskCard。
10. 不要把本地冲突快照误写成 Server JSON schema 的一部分。

## 最终设计结论

Android Phase 3.1 的最小正确范围是：在既有 `CONFLICT` 状态和 Pull/Push 基础上，增加与 Server URL 隔离的本地 `TaskConflictSnapshot`、独立 `PendingConflictQueue`、iOS 等价的差异 UI，以及“保留手机版本/保留电脑版本”的解决编排。

该方案不修改 Server、API、数据库 schema、Task wire 字段或 DailyPlacement；它只把 Android 已存在的冲突状态提升为可持久化、可解释、可操作的本地同步子系统。
