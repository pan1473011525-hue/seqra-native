# Android Phase 2.2 DailyPlacement Sync

分支：`feature/android-phase2`
基线：`930681cb`
范围：Android DailyPlacement 双向同步、本地 pending mutation queue、effective reducer、失败重试、reconciliation 和克制的 UI 状态提示。

## Scope

- Android only；未修改 Server、iOS、Windows、Sync 协议、数据库 schema、Task schema、DailyPlacement schema 或四 Tab 结构。
- 复用现有 Server 的 POST、DELETE、PATCH DailyPlacement endpoint。
- 不实现 QR pairing、后台常驻同步、实时推送或完整冲突中心。

## Existing Behavior

此前 Android 只从 task pull 响应读取 `daily_task_placements`，直接覆盖本地列表。添加会生成 `local-*` placement，移除只修改本地 snapshot，没有持久化 mutation、Server 写入、失败重试或 pull reconciliation。

## Server Contract

Server 已有独立写入协议：

- `POST /api/v1/daily-task-placements`，body `{date, task_id}`，响应 `data` 为 Server placement。
- `DELETE /api/v1/daily-task-placements/:id`，使用 `deleted_at` tombstone，重复删除幂等。
- `PATCH /api/v1/daily-task-placements/reorder`，body `{date, items:[{id, sort_order}]}`。
- `GET /api/v1/tasks?includeDeleted=1` 返回 `daily_task_placements` snapshot。

Server placement 字段为 `id/date/task_id/sort_order/created_at/updated_at/deleted_at`。协议没有 `clientMutationId` 或 placement version，因此 Android 不自行增加字段。

## Mutation Model

新增：

- `DailyPlacementMutationType.ADD / REMOVE / REORDER`
- `MutationState.PENDING / SYNCING / FAILED`
- `PendingDailyPlacementMutation`
- reorder item 的 `taskId/placementId/sortOrder`
- `retryCount/nextRetryAtEpochMs/lastError`

mutation id 使用 UUID；ADD 的本地 placement 保留 `local-*`；所有 mutation 携带规范化 `serverUrl`。

## Effective Placement Reducer

`DailyPlacementReducer` 计算：

```text
server snapshot
→ pending ADD
→ pending REMOVE
→ pending REORDER
→ stable sort
```

规则：

- 同一 `taskId + date` 去重。
- pending ADD 生成 local placement。
- pending REMOVE 隐藏 server placement。
- local ADD 后移除会抵消 ADD，不生成无意义 REMOVE。
- 多次 REORDER 同日期只取最新 mutation。
- 排序 fallback：`sortOrder → createdAt → placementId → taskId`。
- syncing/failed mutation 仍参与 effective 视图，失败不会回滚用户本地 UI。

## Add Flow

1. 检查 effective placements，阻止同任务同日期重复。
2. 创建 `local-*` placement。
3. 持久化 ADD mutation。
4. effective StateFlow 立即显示新任务。
5. health 成功、Pull、Push 或手动重试时提交 POST。
6. Server 返回 placement 后移除 ADD mutation，并用 Server id 替换后续 mutation 引用。

## Remove Flow

- local placement：删除对应 ADD mutation和 reorder 引用，立即从 effective 视图移除。
- server placement：创建 REMOVE mutation，立即隐藏 placement，不删除 task。
- 同步成功后在 server snapshot 中写入本地 tombstone，下一次 pull 仍不会复活。

## Reorder Flow

- 参考 iOS 当前实现：iOS 目前没有拖动排序 UI，但已有 reorder mutation 和 Server PATCH contract。
- Android 采用明确的上移/下移按钮作为平台差异的最小稳定方案。
- 点击完成一次移动后才生成一个按日期合并的 REORDER mutation，不按滚动或拖动像素写 DataStore。
- REORDER 使用 taskId 和 placementId；提交前映射到 Server placement id。

## Sync Flow

单一 `Mutex` 保证同一时间只有一个 DailyPlacement sync job：

1. FIFO 读取当前 Server URL queue。
2. mutation 标记 `SYNCING`。
3. 按 ADD/REMOVE/REORDER 调用现有 endpoint。
4. 成功 mutation 单独移除；部分成功不清空失败项。
5. ADD 成功用 Server placement 替换 local id。
6. 更新 server snapshot 并重新计算 effective placements。
7. 失败 mutation 保留为 `FAILED`，记录错误和 retry count。

触发点：

- health 成功后自动尝试。
- 手动 Pull 后尝试。
- 手动 Push 后尝试。
- 网络恢复后 health 成功时尝试。
- Settings/Today 点击“重试”。

## Retry Policy

- 第一次失败：retry count +1，5 秒后允许自动重试。
- 第二次失败：retry count +1，15 秒后允许自动重试。
- 第三次及以后：不做无限自动重试，等待前台触发或用户手动重试。
- 手动重试绕过 backoff，但仍受 Mutex 和 Server URL 校验保护。
- 网络失败映射 `ConnectionState.DISCONNECTED`；协议失败映射 `ERROR`；同步状态为 `FAILED`。

## Reconciliation

- ADD response 优先使用 Server 返回 placement；协议没有 clientMutationId 时，fallback 只允许严格的 `taskId + date` 映射。
- ADD 成功后更新后续 REMOVE/REORDER 引用，避免 local/server 双份。
- Pull 只替换 server snapshot，不清空 pending queue。
- pending REMOVE/REORDER 在新 snapshot 上重新应用。
- Server 删除 task 后，task 过滤使 placement 不形成幽灵任务；pending 意图保留到下一次明确处理。

## Server URL Isolation

- task、module、DailyPlacement snapshot 和 mutation queue 使用同一套现有 URL normalize + hash namespace 规则。
- queue 读取时再次校验 mutation 的 `serverUrl`。
- 切换 URL 时恢复对应 Server 的 snapshot 和 queue，旧 Server mutation 不会混入新 Server。
- Pull/Push 优先使用已保存 pairing URL，不使用未保存的输入框旧值。

## Connection State Integration

- mutation sync 成功：连接状态保持/更新 `CONNECTED`。
- 网络失败：`DISCONNECTED`。
- HTTP、协议、mapping 或解析失败：`ERROR`。
- DailyPlacement queue 不影响本地任务编辑和缓存读取。

## UI Status

Settings 同步区：

- 无 pending：不增加额外警告。
- 有 pending：显示“今日任务 / N 项待同步”。
- 有 failed：显示“同步失败，N 项待重试”和“重试”。

Today 顶部：

- 有 pending：显示轻量“待同步”。
- 有 failed：显示“同步失败”和“重试”。
- 不新增同步中心，不阻断本地添加、移除、排序。

## Tests

当前 Android unit test 总数：28，均通过：

- 连接状态机：8。
- DailyPlacement mutation codec：8。
- effective reducer：12。

覆盖 codec malformed JSON、server URL 隔离字段、顺序与 retry 字段保留；覆盖 add/remove/reorder、重复去重、pull 后 pending 保留、local/server reconciliation 和稳定排序。

Repository 网络 endpoint 的完整端到端结果依赖真机与在线 Server，列入设备清单，不虚报为 unit test PASS。

## Known Limitations

- Server 没有 clientMutationId；add reconciliation 使用 response 优先、taskId + date 严格 fallback。
- iOS 当前没有 reorder UI，Android 上移/下移属于明确的平台差异。
- 没有完整冲突中心；mapping 失败只保留 mutation 和内部错误。
- Server 停止、局域网断开、离线添加/移除/排序和跨端重启尚未由用户逐项实测。

## Device Test Checklist

用户明早按以下顺序实测：

1. Server 在线：Today 添加 → 待同步 → Push → 电脑端出现 → Pull 不重复。
2. Server 在线：已有 placement 滑动移除 → Push → 电脑端移除 → Pull 不复活。
3. Today 三项任务：使用上移/下移 → Push → 电脑端顺序一致 → App 重启顺序保持。
4. Server 停止：添加/移除/排序 → 本地立即更新 → 强制停止 App → queue 仍存在 → Server 恢复 → 重试成功。
5. 错误 IP：Push 失败后 mutation 保留；切回正确 URL 后手动重试成功。
6. 跨端变化：Android pending add 与电脑端同日变更合并后不重复、不丢 pending。
7. 切换 Server URL：A 的 pending 不出现在 B；切回 A 后恢复。
8. 电脑端删除 task：Android Pull 后不出现幽灵 placement。

## Deferred to Phase 2.3+

- QR 自动配对。
- 完整冲突中心和用户可见冲突详情。
- 后台常驻同步。
- 多端实时推送。
- 深色模式与其他视觉精修。
