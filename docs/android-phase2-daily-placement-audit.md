# Android Phase 2.2 DailyPlacement Audit

审计分支：`feature/android-phase2`
审计基线：`930681cb`
审计日期：2026-07-13

## Android Current State

- `TaskRepository` 从 `/api/v1/tasks?includeDeleted=1` 读取 `daily_task_placements`，保存为按 Server URL namespace 的 snapshot。
- `TodayScreen` 直接消费 `dailyPlacements`，按 `date`、`deletedAt` 和 `sortOrder` 展示。
- 添加会创建 `local-*` placement 并写入 snapshot；移除会删除 local placement，或把 server placement 标记 `deletedAt` 后写入 snapshot。
- 当前没有 DailyPlacement pending mutation queue、写入 API 调用、失败重试或 pull reconciliation。
- 因此 pull 成功会直接覆盖 `_dailyPlacements`，可能抹掉尚未同步的本地添加、移除和未来排序意图。

## iOS Product Source

iOS 的产品真源位于：

- `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementStore.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/DailyPlacementMutationStore.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift`
- `ios/Seqra-iOS/Seqra-iOS/TodayScreen.swift`

iOS 使用 JSON 持久化 server snapshot 和 pending mutation；mutation 类型为 `add/remove/reorder`。有效视图按 server snapshot 加 pending remove/add/reorder 合并，local placement 使用 `local-*` id。添加未完成任务、滑动移除和 reorder mutation 均不依赖 SwiftData。

## Server Contract

Server 已提供独立 endpoint，不需要新增或修改协议：

### Pull

`GET /api/v1/tasks?includeDeleted=1` 返回 `daily_task_placements` 数组。

### Add

`POST /api/v1/daily-task-placements`

请求：

```json
{"date":"yyyy-MM-dd","task_id":"task-id"}
```

响应为 `{ ok: true, data: placement }`，Server 负责生成 placement id 和 sort order；重复任务/日期返回既有 active placement 或 duplicate 错误。

### Remove

`DELETE /api/v1/daily-task-placements/:id`

Server 使用 `deleted_at` tombstone，重复删除是幂等的。

### Reorder

`PATCH /api/v1/daily-task-placements/reorder`

请求：

```json
{"date":"yyyy-MM-dd","items":[{"id":"server-placement-id","sort_order":0}]}
```

Server 在事务中更新指定日期的 active placements。

## Supported Mutations

当前协议支持：

- add：支持，独立 POST。
- remove：支持，独立 DELETE，使用 tombstone。
- reorder：支持，独立 PATCH。
- replace：不支持，也不需要新增。
- delete：通过 DELETE endpoint 软删除 placement。

字段：

- Android/iOS snapshot：`id`、`date`、`taskId/task_id`、`sortOrder/sort_order`、`createdAt/created_at`、`updatedAt/updated_at`、`deletedAt/deleted_at`。
- Server 没有 `clientMutationId`、placement `version` 或 mutation response idempotency 字段。
- Android 将以 FIFO mutation 顺序和安全的 `taskId + date` 映射处理 add reconciliation；不扩展协议。

## Current Gaps

1. Android 添加、移除和排序没有写入 Server。
2. Pull 会覆盖 local snapshot。
3. 没有持久化 mutation queue，App 重启会丢失未上传意图。
4. 没有 effective placement reducer，pending intent 无法覆盖新的 server snapshot。
5. 没有局部成功、失败保留和 retryCount。
6. Today 没有 reorder 操作或待同步数量提示。

## Data Loss Risks

- Server 在线时 Android 添加后，如果未立即 push，下一次 pull 会丢失 local placement。
- Android 对 server placement 的本地移除会被下一次 pull 复活。
- App 被杀或进程重启会丢失仅存在于 snapshot 的未同步意图。
- 未来 reorder 若直接修改 snapshot，pull 可能覆盖用户刚完成的排序。
- local placement 与 Server placement 没有 reconciliation，成功 add 后可能出现双份。

## Proposed Android Architecture

新增：

- `PendingDailyPlacementMutation` 与 `DailyPlacementMutationType`。
- `DailyPlacementMutationCodec`。
- `SettingsDataStore` 中按现有 Server URL namespace 保存/读取/清理 queue。
- `DailyPlacementReducer`：server snapshot + pending mutations → effective placements。
- Repository 的 add/remove/reorder API 只修改 pending intent 和 effective StateFlow。
- API 层复用 Server 的 POST/DELETE/PATCH endpoint。
- 同步 job 使用 Mutex、FIFO、部分成功保留和 retryCount。

Today 只消费 effective placements，不直接消费 server snapshot。

## Protocol Decision

状态：PASS

Server 已有完整 DailyPlacement 写入 contract，本阶段不修改 Server，不修改数据库 schema，不修改 iOS/Windows。

## Blocking Issues

状态：NONE

没有发现必须跨端修改的 blocker。因为 Server 没有 `clientMutationId`，Android add reconciliation 将优先使用成功 response 的 placement，并以严格的 `taskId + date` 映射作为 fallback；排序只对已有 server placement 提交，local add 在获得 server response 前保留本地顺序。
