# Seqra 2.0 Data Migration Impact

版本：v1.2 Frozen
状态：Schema v3 本地完整性约束已加入 macOS / Server 迁移合同；iOS 在 SwiftData 自动执行加法迁移前创建本地存储快照，并通过模型与同步合同保持同一关系语义

## 1. 评估结论

Seqra 2.0 的产品模型可以分为两类：

| 能力 | 是否需要迁移 | 结论 |
|---|---|---|
| Today 自然日任务 | 否 | 复用 `PlannerTask.start/end` 与 `CycleCalculator`。 |
| Data Timeline | 否 | 复用 Task 时间字段，查询层派生甘特条。 |
| Daily Focus | 已实施 | 复用已同步的 `daily_task_placements`，保留独立关系。 |
| Task Step | 已实施 | 在 Task 上增加父 id 与步骤排序，并升级 Task payload。 |
| 正式 Space / Space Module | 已实施 | 保留 Project 为 Space 根，新增 Module 与 Task 外键。 |
| Space 原型节点布局 | 否 | 保持会话级 UI 状态，不能提前持久化。 |

## 2. Daily Focus 与 daily_task_placements

### 当前事实

已有实体：

```text
daily_task_placements
├── id
├── date
├── task_id
├── sort_order
├── created_at
├── updated_at
└── deleted_at
```

当前路径：

```text
Mac SQLite
  ↓
LAN Server /api/v1/tasks 与 daily-task-placements API
  ↓
iOS / Android / Windows daily placement 读取
```

### 推荐

Daily Focus 优先复用 placement，而不是新增 `daily_focus` 表。产品层把它解释为“某自然日的人工重点排序”，技术字段保持不变。

### 已实施约束

- macOS 与 iOS 均支持创建、删除与排序；Server 以 `date + task_id` 去重。
- 同日重复添加会返回服务端 canonical placement id；macOS 立即重映射后续排序 / 删除意图，iOS 以 Task id 映射排序项后刷新服务端 placement。
- Today 只展示顶层 Task；Step 的完成进度仅作为父 Task 的辅助上下文，不能隐藏、完成或替代父 Task。
- Task 变更日期不修改 placement 历史关系，Today 自然日任务候选与人工 Daily Focus 分别计算。

### 风险

最高风险是以“重命名 UI”为由改变已有 placement 的 API 或语义，导致四端对 Daily Focus 排序产生不一致结果。

## 3. Task Step

### Schema v2 实体

```text
tasks
├── parent_task_id TEXT NULL → tasks.id
└── step_order REAL NOT NULL DEFAULT 0
```

### SQLite 影响

- 为 `tasks` 增加两个增量字段和父级查询索引，不改变既有字段含义。
- 回填为空：所有现有 Task 默认是独立 Task。
- 添加外键或应用层完整性校验，禁止自己指向自己、循环关系和超过一层的层级。
- 需要定义父删除、恢复、子移动、孤儿 Task 与软删除行为。

### Repository 影响

- 为 `PlannerTask` 增加 `parentTaskID` 与 `stepOrder` 投影，并提供父子查询、保存、排序、删除 / 恢复接口。
- Today、Cycle、Data 查询需统一排除 Step，且保留其父 Task，避免子项与父项重复计数。

### Server 与 Sync 影响

- 扩展现有 Task payload，增加 `parent_task_id` 与 `step_order`。
- 需要拉取、推送、软删除、冲突和顺序更新语义。
- Server 以 sync protocol v2 为最低版本；未升级客户端不能参与同步。

### 平台影响

| 平台 | 需要的工作 |
|---|---|
| macOS | Inspector、Task Workspace、Today/Cycle/Data 顶层 Task 查询与 Step 编辑。 |
| iOS | 本地模型 / DTO、父子详情与安全降级。 |
| Android | 数据层、同步 DTO、任务列表去重与详情。 |
| Windows | TypeScript model、SQLite / LAN pull-push、任务视图去重。 |

### iOS 本地迁移保护

- App 启动时，在 SwiftData 首次打开现有存储前扫描本 App 的 Application Support 目录中的 `.store` 及 WAL / SHM sidecar，并复制到 `SeqraBackups/schema-v3-<timestamp>`。
- 备份只复制文件，不移动、重命名或直接打开旧 SwiftData store；原有默认存储位置保持不变。
- 只有 `ModelContainer` 成功创建后才写入本地升级完成标记；失败时不会把该版本误标记为已迁移。
- 该保护只覆盖本机回滚材料，不改变 Server payload、Sync 协议或其他端数据。

## 4. Space 与 Space Module

### 当前基础

物理 `projects` 表已作为产品层的 Space 根使用。macOS `PlannerTask`、SQLite Repository、Server DTO 与 iOS `TaskItem` 均已投影并同步 `project_id`；`space_modules` 与 `tasks.space_module_id` 已纳入 Schema v2。

Android 与 Windows 保持稳定版本，尚未接入 protocol v2 写入；它们在独立迁移阶段前不得参与 v2 同步。

### Schema v2 归属合同

```text
projects (product name: Space)
  ↓ project_id
tasks
  ↓ space_module_id (optional)
space_modules
```

首版限制一个 Task 至多一个 Space 与一个 Space Module，且不支持多层 Space Module。

### SQLite / Repository / Server 影响

- SQLite：新增 `space_modules` 表，为 `tasks` 增加 `space_module_id`；迁移前备份，迁移后可回滚。
- Repository：需要 Space、Module、Task 归属查询；不能让 View 直接拼 SQL。
- Server：补齐 `project_id` 的保真读写，新增 `space_modules` 同步，并扩展 Task payload。
- 布局：Space Node Position 不进入首个数据迁移批次，避免把视觉拖拽与业务归属耦合。

### Schema v3 本地完整性约束

Schema v3 不新增业务字段，只把已经冻结的关系合同下沉到 SQLite trigger。每次升级仍先创建可恢复备份，并在同一事务中建 trigger、校验、写入 schema version。

- `space_module_id` 必须引用未删除的 Module，且 Module 的 `project_id` 必须等于 Task 的 `project_id`。
- `parent_task_id` 不得指向自身、已删除 Task 或另一个 Step，因此 Task Step 固定只有一层。
- Step 的 Space / Module 必须精确继承父 Task；离线错误写入会在本地失败，而不是等同步后才被拒绝。
- macOS 本地 schema version 从 `2` 升为 `3`；Server schema version 从 `3` 升为 `4`。最低同步协议仍为 `2`，因为 payload 没有新增或改义。

## 5. Data Timeline

### 数据来源

首版只读取：

```text
PlannerTask.start
PlannerTask.end
PlannerTask.status
PlannerTask.priority
PlannerTask.module
```

不新增甘特表、进度表或 Activity 表。

### 影响

- SQLite：无。
- Repository：无必需变更；可后续增加只读查询优化。
- Server：无。
- iOS / Android / Windows：无协议变更；各端可按原字段实现不同原生 Timeline UI。

### 未来兼容

当 Task Step 与 Space 落地后，Data 只调整聚合和过滤：

```text
Space → Space Module → Task
Task → Task Step
```

时间条仍从 Task 本身的起止日期计算，不增加新的 Timeline 数据源。

## 6. 统一同步决策门

任何会影响数据或协议的工作都必须依次通过：

```text
产品语义冻结
  ↓
SQLite 迁移设计
  ↓
Repository 读写设计
  ↓
Server payload 与 schema version
  ↓
最低协议版本拒绝策略
  ↓
四端构建与同步验证
```

未通过前，macOS 仅可实现只读派生 UI 或会话级交互，不得偷偷写入新字段、新表或现有 Canvas 数据。
