# Sync Design: 序格 Seqra LAN Server ↔ Mac App

**状态：设计草案，尚未实现。**

本文档定义本地 SQLite 与 LAN server 之间的数据同步策略。下一阶段在编写 `POST/PUT/DELETE` API 前，必须先确认本设计。

---

## 1. 职责边界

| 组件 | 职责 |
|------|------|
| **Mac App SQLite** | 本地主数据源，离线可读写，所有 UI 显示均来源于此 |
| **LAN Server SQLite** | 服务端共享数据源，由 Node 服务独占读写，Mac App 通过 HTTP API 访问 |
| **PlannerRepository** | 本地数据抽象层，同步逻辑应通过 repository 或独立 SyncService 实现 |
| **HTTP API** | 服务端暴露的 REST 接口，同步时使用 POST/PUT/DELETE |

## 2. 数据权威策略

**建议：本地优先 + 服务端合并（双向同步）**

- 本地 SQLite 始终是 UI 的 source of truth。
- 用户在 Mac App 中的操作立即写入本地 SQLite，标记 `sync_status = pending_*`。
- 网络可用时，Mac App 将本地变更推送到服务端。
- 服务端合并变更后，Mac App 拉取服务端最新数据并更新本地。
- 冲突以 `updated_at` + `version` 字段判断：
  - 服务端 version 更高 → 服务端胜出
  - 本地 version 更高 → 本地胜出，下次推送到服务端
  - version 相同但 updated_at 不同 → 以 updated_at 较新者为准

第一版**不建议**自动后台同步。用户手动点击"同步"按钮触发。

## 3. 字段映射

Mac App 本地字段（camelCase）与 LAN server 字段（snake_case）映射：

| Mac App (SQLite) | LAN Server | 说明 |
|------|------|------|
| `id` | `id` | 统一使用 UUID |
| `title` | `title` | |
| `note` | `description` | **命名不同**——Mac 本地叫 note，服务端叫 description |
| `module` | `module` | |
| `status` | `status` | |
| `priority` | `priority` | |
| `noteColor` | `note_color` | |
| `owner` | `owner_name` | **Mac 本地只有 owner 字符串，服务端有 owner_id + owner_name** |
| — | `owner_id` | 服务端外键，Mac 本地不存储 |
| `projectId`（未来） | `project_id` | |
| `start` | `start_date` | |
| `end` | `due_date` | |
| `deletedAt` | `deleted_at` | 软删除标记 |
| `order` | `sort_order` | **命名不同** |
| `version` | `version` | 乐观锁 |
| `lastModifiedBy` | `last_modified_by` | |
| `syncStatus` | `sync_status` | |
| `createdAt` | `created_at` | |
| `updatedAt` | `updated_at` | |

**模块（modules）字段映射：**

| Mac App | LAN Server | 说明 |
|------|------|------|
| `name` | `name` | 唯一匹配键 |

**用户（users）映射：**

- Mac App 本地默认用户对应服务端 `local_user`（id = `local_user`）。
- 当前阶段不涉多用户，owner 字段暂时映射到 `owner_name`。

## 4. sync_status 状态流转

```
synced ──(本地修改)──▶ pending_update ──(push成功)──▶ synced
synced ──(本地删除)──▶ pending_delete ──(push成功)──▶ (服务端软删除)
(新建任务)──────────▶ pending_create ──(push成功)──▶ synced
```

| 状态 | 含义 |
|------|------|
| `synced` | 本地与服务端一致 |
| `pending_create` | 本地新建，待推送到服务端 |
| `pending_update` | 本地已修改，待推送 |
| `pending_delete` | 本地已软删除，待推送 |
| `conflict` | 推送或拉取时检测到冲突 |

## 5. 冲突判断规则

当拉取服务端数据并与本地对比时：

```
if local.version < server.version:
    → 服务端胜出，覆盖本地
elif local.version > server.version:
    → 本地胜出，保留本地（下次推送覆盖服务端）
elif local.version == server.version:
    if local.updated_at < server.updated_at:
        → 服务端胜出
    else:
        → 本地胜出
```

## 6. 删除同步策略

- 软删除优先：`deleted_at IS NOT NULL` 标记为已删除。
- 不直接硬删除（`DELETE FROM tasks`），避免数据丢失。
- Mac App 已有 15 天垃圾箱和回收站 UI，与软删除兼容。
- 服务端任务查询默认过滤 `deleted_at IS NOT NULL`，除非传 `includeDeleted=1`。

## 7. 第一版同步范围

- **手动触发**：用户在 Mac App 中点击"同步"按钮。
- **不自动后台同步**：避免意外覆盖和网络消耗。
- 同步方向：先 pull（拉取服务端最新数据），再 push（推送本地变更）。
- 同步内容：tasks 表优先。modules、projects 后续扩展。
- 首版 sync_events 表仅建表，不写事件日志。

## 8. 同步前必须准备的基础设施

在实现同步写入代码之前，必须先完成：

1. **服务端认证**：最小 token 鉴权（见 `docs/server-security.md`）
2. **服务端 POST/PUT/DELETE API**：tasks CRUD 端点
3. **Mac App SyncService**：独立于 PlannerStore 的同步服务
4. **冲突检测逻辑**：version + updated_at 比较
5. **本地字段 ↔ 服务端字段 映射层**
6. **手动同步按钮 UI**
