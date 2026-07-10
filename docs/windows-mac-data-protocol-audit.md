# Windows 对齐 Mac/iOS 数据协议最终审计

审计日期：2026-07-10

审计基线：
- 当前分支：`main`
- 当前 HEAD：`d502503f fix(windows): clarify data backup boundaries`
- Mac 端是标准；iOS 已按 Mac 匹配；Windows 仅负责对齐。
- 本轮只审计数据协议，不修改业务代码、不打包、不提交。

## 0. 结论摘要

Windows 当前已把主要功能语义拉回 Mac/iOS 标准：任务、今日任务 placement、任务画布 text/image、SQLite 备份边界、legacy JSON 边界、LAN task metadata 和 daily placement 已基本对齐。

但“表面功能一致”仍不等于“协议完全一致”。当前最大剩余风险集中在三处：

1. **Canvas 尚无 LAN / Server payload**：Mac 和 Windows 都有 `task_canvas_items` 本地表，但 server schema/API 当前没有 `task_canvas_items`，因此 Mac → Server → Windows 或 Windows → Server → Mac 不能同步画布。这是 Canvas 跨端数据互通的 P0。
2. **Windows Module 运行时仍是 `string[]`**：SQLite 有 `modules.id/sort_order/created_at/updated_at/deleted_at`，server 也返回 module DTO，但 Windows TS/Rust 对 UI 暴露为模块名数组，会丢 module id/order/tombstone metadata。这是 P1。
3. **Windows task sync metadata 已透传但状态流转仍偏弱**：Windows push 带 `version/updatedAt/lastModifiedBy/deletedAt`，但本地编辑未使用 `pending_update` 状态流，push accepted 后也未把 server accepted version 回写本地。这是 P1。

建议：在继续做新功能前，先补 Canvas sync 协议设计与实现；其次补 Windows module DTO；然后补 Windows push accepted result 回写和 pending 状态流。

## 1. 当前 Git 状态

开始审计前状态：

```text
branch: main
HEAD: d502503f fix(windows): clarify data backup boundaries
status: ?? reasonix.toml
```

`reasonix.toml` 本轮继续忽略。

## 2. Task 数据模型审计

### 2.1 字段级对齐表

| 字段 | Mac | Windows | Server | 状态 |
|-|-|-|-|-|
| id | `PlannerTask.id: UUID` / SQLite `tasks.id TEXT` | TS `id: string` / Rust `id: String` / SQLite `id TEXT` | `id TEXT` | ✅ UUID 字符串语义一致 |
| title | `title: String` / `title TEXT` | `title: string` / `title TEXT` | `title TEXT` | ✅ 一致 |
| note | `note: String` 映射 SQLite `description` | TS `note` / Rust `note` 映射 SQLite `description` | `description` | ✅ 字段名不同但语义一致 |
| moduleId | Mac 标准不是 module id 引用，任务持有 `module: String` | Windows 也是 `module: string` | Server task `module TEXT` | ✅ 当前任务关联方式一致；module 表 id 不参与 task 外键 |
| assignee | `owner: String` / SQLite `owner_name`，默认 `我` | TS `owner` / SQLite `owner_name` | `owner_name`，另有 `owner_id` | ✅ UI 语义一致；`owner_id` 固定 `local_user` |
| status | `TaskStatus`: `待开始/规划中/推进中/已完成` | TS union 同四值 | `status TEXT` | ✅ 中文 enum 一致 |
| priority | `TaskPriority`: `高/中/低` | TS union 同三值 | `priority TEXT` | ✅ 中文 enum 一致 |
| color | Mac `noteColor` / SQLite `note_color`，值 `sage/sky/lavender/wheat/peach/paper` | TS `noteColor` 同值 | `note_color` | ✅ 一致 |
| startDate | Mac `start: Date`，SQLite/API `start_date` 为 `yyyy-MM-dd` | TS `start: string`，格式 `yyyy-MM-dd` | `start_date` | ✅ 存储/协议一致；UI 展示可不同 |
| dueDate | Mac `end: Date`，SQLite/API `due_date` 为 `yyyy-MM-dd` | TS `end: string`，格式 `yyyy-MM-dd` | `due_date` | ✅ 存储/协议一致 |
| createdAt | Mac `Date` / SQLite `created_at TEXT` ISO | TS optional `createdAt` / Rust optional / SQLite `created_at` | `created_at` ISO | ✅ 已透传；新增任务默认由 DB/server 补 |
| updatedAt | Mac `Date` / SQLite `updated_at TEXT` ISO | TS optional `updatedAt` / Rust optional / SQLite `updated_at` | `updated_at` ISO | ✅ 已透传；Windows 本地编辑会刷新 DB `updated_at` |
| version | Mac `Int` / SQLite `version INTEGER` | TS optional `version` / Rust optional / SQLite `version` | `version INTEGER` | ⚠️ 透传已补；push accepted 后未回写本地版本 |
| syncStatus | Mac `SyncStatus`：`synced/pending_create/pending_update/pending_delete/conflict` | TS union + string；SQLite `sync_status` | `sync_status` | ⚠️ 字段存在；Windows 本地流转弱，主要依赖 push-all |
| lastModifiedBy | Mac `String`，默认 `local_user` | TS optional / Rust optional / SQLite `last_modified_by` | `last_modified_by` | ✅ 已透传；Windows 固定 `local_user` |
| deletedAt | Mac `Date?` / SQLite `deleted_at` tombstone | TS `deletedAt?: string|null` / SQLite `deleted_at` | `deleted_at` | ✅ soft delete 一致 |

### 2.2 日期、enum、null 行为

- `start_date` / `due_date`：三端协议均应使用 `yyyy-MM-dd`，不能使用 `toISOString().slice(0,10)` 造成时区偏移。Windows `normalizeDay` 手动组装本地日期，符合约束。
- `created_at` / `updated_at` / `deleted_at`：server 使用 ISO timestamp；Mac/iOS 解析为 `Date`；Windows 以字符串保存和透传。
- `deleted_at = NULL` 表示 active；非空表示软删除。回收站、同步和备份都应保留 tombstone。
- iOS push 有特殊保护：不会用手机端默认 `paper` / `sort_order=0` 覆盖 desktop-only 字段。Windows push 当前会发送自己的 `note_color/sort_order`，这符合 Windows 作为桌面端的写入语义。

### 2.3 风险

| 风险 | 等级 | 说明 |
|-|-|-|
| Windows push accepted 后不回写 server 返回的 `version` | P1 | server `/api/v1/sync/push` 会对 existing task 做 optimistic locking 并返回 accepted task/version；Windows 目前只统计 accepted/rejected，不更新本地 task metadata，下一次 push 可能因为本地版本落后而冲突。 |
| Windows 本地编辑不使用 `pending_update/pending_delete` 状态流 | P1 | 字段存在，但语义弱于 Mac/iOS 同步设计；当前靠 push-all 规避，后续若改成 pending-only push 会出问题。 |

## 3. Module 数据模型审计

### 3.1 Mac 标准

- UI/`PlannerData` 暴露为 `modules: [String]`。
- SQLite 有 `modules(id, name, sort_order, created_at, updated_at, deleted_at)`。
- `tasks.module` 存模块名称字符串，不存 module id。
- 删除模块时，Mac UI 会处理任务替换/模块列表更新。

### 3.2 Windows 当前

- TS `PlannerData.modules: string[]`。
- Rust `PlannerData.modules: Vec<String>`。
- SQLite 有 `modules(id, name, sort_order, created_at, updated_at, deleted_at)`。
- `load_modules()` 只返回 active module name。
- `save_modules()` 按传入字符串列表 soft-delete 不在列表中的 module，并 upsert 当前列表。
- LAN pull 会读取 server `modules` DTO，但只取 `.name`，再与任务模块和 fallback modules 合并为 `string[]`。

### 3.3 Server / iOS

- Server `modules` 表有 id/name/sort_order/created_at/updated_at/deleted_at。
- `/api/v1/tasks?includeDeleted=1` 返回 `modules` DTO。
- iOS `SharedModuleStore` 保存 server module DTO，并暴露 `names`。

### 3.4 结论

| 项 | 状态 |
|-|-|
| 任务关联 module name | ✅ 三端一致 |
| module id/order/tombstone metadata | ⚠️ Windows UI/repository 对外丢失 |
| 左侧模块统计 | ✅ Windows 为 UI 计算，按未删除 tasks 统计，不影响协议 |
| module LAN 完整同步 | ⚠️ pull 只保留 name；push 不发送 module DTO |

风险等级：**P1**。当前不一定导致任务数据丢失，因为 task 持有 module name；但会丢 module 表 metadata，且 server/iOS 已经保留更多信息。

## 4. Daily Board 审计

### 4.1 Mac/iOS 标准

`daily_task_placements` 是今日任务唯一标准，不保存任务副本。

字段：

```text
id
taskId / task_id
date
sortOrder / sort_order
createdAt / created_at
updatedAt / updated_at
deletedAt / deleted_at
```

语义：
- placement 引用 task。
- 添加今日任务 = 创建或恢复 placement。
- 移除今日任务 = soft-delete placement，不删除原 task。
- 排序 = 更新 placement `sort_order`。

### 4.2 Windows 当前

- SQLite `daily_task_placements` 字段与 Mac 对齐。
- TS `DailyTaskPlacement` 与 Mac/iOS 字段语义一致。
- `DailyBoard` 从所有未完成 task 中选择，并通过 placement 展示。
- `addDailyPlacement` 创建/恢复 placement。
- `removeDailyPlacement` soft-delete placement。
- `replaceDailyPlacementsFromSync` 用 server active placements 对齐本地 active placement 集合。
- `upsertDailyPlacements` 用于单条 server mutation 返回值合并。

### 4.3 LAN 同步

- Server GET `/api/v1/tasks?includeDeleted=1` 返回 active `daily_task_placements`。
- Server POST `/api/v1/daily-task-placements` 创建或恢复 placement。
- Server DELETE `/api/v1/daily-task-placements/:id` soft-delete placement。
- Server PATCH `/api/v1/daily-task-placements/reorder` 支持排序。
- Windows pull 已解析并落库 `daily_task_placements`。
- Windows add/remove 已调用 POST/DELETE mutation。
- Windows 当前未发现 DailyBoard UI reorder 入口；因此 reorder mutation 尚未接 UI。

### 4.4 结论

| 项 | 状态 |
|-|-|
| 是否引用 task | ✅ 是 |
| 是否复制任务 | ✅ 否 |
| add/remove 语义 | ✅ 与 Mac 一致 |
| soft delete | ✅ 一致 |
| LAN pull | ✅ 已接 |
| LAN add/remove | ✅ 已接 |
| LAN reorder | ⚠️ Server 支持；Windows UI 未暴露排序时可暂缓 |

风险等级：**P2**。主要剩余点是 reorder mutation 的 UI 触发场景，目前不是数据错误。

## 5. Task Canvas 审计

### 5.1 Mac 标准

Canvas 不是任务管理，不是任务卡片看板。它是：

> 每个任务独立的图片 + 文字随想速记 / 创意画布。

Mac `TaskCanvasItem` 字段：

```text
id
taskId
itemType: text | image
textContent
imagePath
x
y
width
height
zIndex
rotation
textFontSize
textColor
textBold
textItalic
textAlignment
groupId
createdAt
updatedAt
deletedAt
```

图片存储：`CanvasAssetService.copyImage(from:)` 复制到 App Support `canvas-assets/`，SQLite 保存 copied absolute path。

### 5.2 Windows 当前

- SQLite `task_canvas_items` 已迁移到 Mac 等价字段。
- Rust `CanvasItem` / TS `TaskCanvasItem` 字段与 Mac 对齐。
- `migrate_task_canvas_to_mac_schema` 会把旧 task-card canvas 表备份为 `task_canvas_items_legacy_task_cards` 并重建主表，避免把旧 `taskId` 错当新 owner task id。
- UI `TaskCanvas` 已是当前任务专属 text/image board。
- 图片导入通过 `import_canvas_image` 复制到 Windows app data `Seqra/canvas-assets/`，SQLite 保存 copied path。
- 删除为 soft-delete item。
- `groupId` 字段存在，但 Windows UI 尚未实现 grouping。

### 5.3 任务卡片语义残留检查

当前 Windows 主路径未发现把 Canvas item 当“任务卡片引用”的字段：
- `owner_task_id` 不在新主表 schema。
- `task_canvas_items` 主表 `task_id` 语义为 Canvas 所属任务 id。
- UI 添加入口是添加文字/添加图片，不是添加任务。

仍保留：
- `task_canvas_items_legacy_task_cards` 旧表备份。这是安全迁移留档，不参与 UI，不应视为语义残留。

### 5.4 LAN / JSON / Backup

| 通道 | 状态 |
|-|-|
| SQLite backup | ✅ 整库包含 `task_canvas_items` |
| Legacy JSON | ✅ 不包含 Canvas，符合边界 |
| LAN Server | ❌ server schema/API 当前无 `task_canvas_items` |
| Mac ↔ Windows Canvas sync | ❌ 不能通过现有 LAN 完成 |

风险等级：**P0**。本地模型已回正，但跨端 Canvas 数据协议尚不存在。

## 6. JSON Import / Export 审计

### 6.1 标准边界

当前 JSON 是 legacy format：

```json
{
  "tasks": [],
  "modules": []
}
```

用途：轻量迁移。

不包含：
- `daily_task_placements`
- `task_canvas_items`
- `sync_state`
- `server_meta`
- `sync_events`
- `devices`
- canvas image asset files

### 6.2 Windows 当前

- `export_planner_json` / `import_planner_json` 使用 `PlannerData { tasks, modules }`。
- 设置页文案已明确 JSON 只含任务和模块，不是完整备份。
- 未发现 daily placement / canvas / sync state 混入 legacy JSON。
- 因 Windows `PlannerTask` 已补 metadata optional 字段，导出的 task 可能包含 task metadata；这仍属于 tasks 内字段，不等于扩大 JSON 到完整业务备份。

### 6.3 结论

| 项 | 状态 |
|-|-|
| 只含 tasks/modules | ✅ |
| daily placements 未混入 | ✅ |
| canvas 未混入 | ✅ |
| sync state 未混入 | ✅ |
| 用户边界说明 | ✅ 设置页已补 |

风险等级：**P2**。当前边界清晰；后续如要完整迁移，应新增版本化 JSON v2，不能破坏 legacy。

## 7. SQLite Backup 审计

### 7.1 Mac 标准

- Mac `SQLiteBackupService` 使用整库 SQLite 备份。
- 校验包含：只读 open、`PRAGMA integrity_check`、required tables、task/module count。
- 当前 Mac required tables 仍是 `tasks/modules/users/projects/sync_state`。

### 7.2 Windows 当前

- `create_manual_backup` 使用 `VACUUM INTO` 创建 `.sqlite`。
- 新备份创建后会校验 extended tables。
- `restore_sqlite_backup` 流程：
  1. validate backup file 核心结构
  2. create pre-restore backup
  3. checkpoint WAL
  4. replace main db
  5. reopen SQLite
  6. `create_schema()` / migration
  7. validate main db extended tables
- extended required tables：
  - `daily_task_placements`
  - `task_canvas_items`

### 7.3 结论

| 表 | Windows backup | Windows restore validation |
|-|-|-|
| users | ✅ | ✅ |
| projects | ✅ | ✅ |
| tasks | ✅ | ✅ |
| modules | ✅ | ✅ |
| sync_state | ✅ | ✅ |
| daily_task_placements | ✅ | ✅ 恢复后校验 |
| task_canvas_items | ✅ | ✅ 恢复后校验 |

风险等级：**P2**。Windows 已比 Mac required table 检查更完整；注意 canvas 图片素材是路径引用，不随 SQLite 文件复制。

## 8. LAN Sync 审计

### 8.1 Server 当前 payload

支持：
- `tasks`
- `modules`（GET `/api/v1/tasks?includeDeleted=1` 附带）
- `daily_task_placements`（GET 附带 active placements）
- task sync metadata：`version/updated_at/last_modified_by/deleted_at/sync_status`

不支持：
- `task_canvas_items`
- canvas image assets
- module mutation push

### 8.2 Mac → Server → Windows

| 数据 | 当前状态 |
|-|-|
| tasks | ✅ server GET → Windows `toPlannerTask` |
| task metadata | ✅ Windows 已解析 `created_at/updated_at/version/sync_status/last_modified_by` |
| modules | ⚠️ Windows 只保留 name，不保留 id/sort_order/deleted_at |
| daily placements | ✅ Windows pull 落库 |
| canvas | ❌ server 无 payload |

### 8.3 Windows → Server → Mac

| 数据 | 当前状态 |
|-|-|
| tasks | ✅ Windows push `/api/v1/sync/push` |
| task metadata | ⚠️ push 带 version，但 accepted version 未回写本地 |
| task delete tombstone | ✅ `deleted_at` 发送 |
| daily add/remove | ✅ Windows 调 POST/DELETE placement endpoint |
| daily reorder | ⚠️ Server 支持，Windows UI 暂未明显暴露 |
| modules | ❌ Windows 不 push module DTO |
| canvas | ❌ server 无 payload |

### 8.4 关键字段

| 字段 | Pull | Push | 风险 |
|-|-|-|-|
| version | ✅ | ✅ | P1：accepted 后未回写 |
| updatedAt / updated_at | ✅ | ✅ | P1：local pending 状态弱 |
| lastModifiedBy | ✅ | ✅ | 低 |
| deletedAt / deleted_at | ✅ | ✅ | 低 |

### 8.5 结论

LAN tasks + daily placements 已可用，但还不是“全业务协议”。Canvas sync 是 P0；modules metadata 和 push result 回写是 P1。

## 9. 设置 / UI 状态数据审计

| 数据 | Windows 当前存储 | Mac/iOS 对照 | 风险 |
|-|-|-|-|
| 任务 | SQLite `tasks` | Mac SQLite / iOS SwiftData + cache | 低 |
| 模块 | SQLite 表存在；TS 暴露 string[] | Mac SQLite + string UI；iOS SharedModuleStore DTO | P1 metadata loss |
| 今日任务 | SQLite `daily_task_placements` | Mac SQLite / iOS JSON placement store | 低 |
| Canvas | SQLite `task_canvas_items` + app data `canvas-assets` | Mac SQLite + App Support `canvas-assets` | P0 for LAN sync only |
| theme | `localStorage seqra.themeMode` | Mac/iOS 平台设置不同 | P2 |
| LAN config | `localStorage seqra.lanSync.config` | iOS UserDefaults serverURL；Mac settings/service | P2；未加 token |
| settings panel UI state | React memory | 平台差异可接受 | 低 |
| backup list / restore confirm | React memory + SQLite backup files | Mac backup list service | 低 |
| legacy daily migration flag | localStorage | Windows 专用迁移痕迹 | P2 |
| browser fallback planner data | localStorage fallback | 开发态 fallback | P2；Tauri 正式不应依赖 |

## 10. P0 必须修复

| 问题 | 影响 | 建议修复 |
|-|-|-|
| LAN / Server 不支持 `task_canvas_items` 和 canvas assets | Mac/Windows Canvas 本地模型虽一致，但无法跨端同步；用户会以为 LAN 已覆盖全部业务数据，实际 Canvas 丢失 | 设计 `task_canvas_items` server schema/API；增加 canvas item pull/push；明确图片 asset 同步策略 |

## 11. P1 应该修复

| 问题 | 影响 | 建议修复 |
|-|-|-|
| Windows module 运行时只保留 string[] | LAN pull 丢 module id/sort_order/deleted_at；后续模块排序/删除跨端会漂移 | 新增 Windows `PlannerModule` DTO；repository 保留 metadata；UI 可继续消费 name |
| Windows push accepted result 不回写 task version | 下一次 push 可能因本地 version 旧而冲突，用户看到“刚同步完又冲突” | `lanSyncService.pushPlannerData` 返回 accepted task；App/repository 合并 accepted metadata |
| Windows syncStatus 流转弱 | 当前 push-all 尚能工作；后续 pending-only 或冲突 UI 会不可靠 | 本地 create/update/delete stamp `pending_*`，push accepted 后置 `synced` |
| Server GET 只返回 active `daily_task_placements` | Windows replace 可对齐 active 集合，但无法显式接收 daily placement tombstone 历史 | 若未来需要完整冲突/恢复，增加 includeDeleted daily placements 或 changes endpoint |
| SQLite backup 不包含 canvas image binary，只保存路径 | 换机或移动 app data 时，Canvas 图片可能缺失 | 后续备份 v2 需要把 `canvas-assets/` 纳入包或做 asset manifest |

## 12. P2 后续优化

| 问题 | 影响 | 建议 |
|-|-|-|
| Windows DailyBoard reorder mutation 暂未接 UI | 若后续增加今日任务排序，需要同步 PATCH reorder | UI 增加排序后再接 mutation |
| Windows theme/LAN config 使用 localStorage | 跨设备不需要同步，但重装 WebView 数据可能丢 | 可迁移到 SQLite settings 表，但不是当前协议阻塞 |
| legacy JSON 导出包含 task metadata optional 字段 | 老版解析通常可忽略，但“legacy”边界需继续说明 | 保持文案；若有兼容问题再做导出兼容开关 |
| Mac backup required table 尚未纳入 daily/canvas | Windows 已补；Mac 后续可同步增强 | Mac 单独排期，不在 Windows 本轮修改 |
| Server security token 仍是设计草案 | LAN 写入 API 当前偏测试环境 | 上线前实现 `Authorization: Bearer` |

## 13. Windows 与 Mac 当前一致率评估

| 模块 | 一致率 | 说明 |
|-|-|-|
| Task 基础字段 | 95% | 字段和 enum 基本一致；剩余 sync result 回写/状态流转 |
| Module | 70% | task 关联一致，但 module metadata 未完整暴露/同步 |
| Daily Board | 90% | placement 语义一致；reorder sync 随 UI 待补 |
| Task Canvas 本地 | 90% | schema/语义已回正；group UI 等高级能力未全量实现 |
| Task Canvas LAN | 0% | server 无 canvas payload |
| JSON legacy | 95% | 边界一致，文案已清晰 |
| SQLite Backup | 90% | Windows 已校验扩展表；图片 asset 仍是路径引用 |
| LAN task sync | 80% | metadata 已透传；accepted 回写和 pending 状态流仍需补 |
| Settings/UI state | 85% | 本地 UI 状态可接受，LAN config/security 后续增强 |

综合估计：**约 82%**。如果只看本地功能可用性，Windows 已接近 Mac；如果看全业务跨端协议，主要缺口是 Canvas sync、module metadata、sync result 回写。

## 14. 下一阶段建议修复顺序

### 1. Canvas LAN 协议设计与实现

- 目标：让 `task_canvas_items` 能 Mac/Windows 互通。
- 修改范围：server schema/API、Mac sync、Windows LAN service/repository；iOS 可暂不接 Canvas。
- 必须先决定图片 asset 策略：只同步 metadata、局域网上传文件、还是备份包式复制。
- 风险：P0。

### 2. Windows task push accepted 回写

- 目标：push 成功后把 server 返回的 `version/updated_at/sync_status` 写回 Windows SQLite。
- 修改范围：`lanSyncService.ts`、`plannerRepository.ts`、Rust save path 或 dedicated metadata merge。
- 风险：P1。

### 3. Windows syncStatus 状态流转

- 目标：create/update/delete 明确标记 `pending_*`，push accepted 后 `synced`。
- 修改范围：App save/delete/restore、Rust save metadata、LAN push result merge。
- 风险：P1。

### 4. Module metadata DTO

- 目标：Windows 保留 `modules.id/sort_order/created_at/updated_at/deleted_at`，UI 继续用 name。
- 修改范围：TS types、Rust DTO、repository、LAN pull/push 策略。
- 风险：P1。

### 5. Backup asset story

- 目标：完整备份不只保存 SQLite，还能恢复 canvas image assets。
- 修改范围：备份格式或 asset manifest；需要单独设计，不要塞进 legacy JSON。
- 风险：P1。

