# Seqra 2.0 数据迁移方案

版本：v2.1 Frozen
状态：schema v3 完整性迁移已授权

## 1. 总原则

Seqra 2.0 采用统一 v2 升级，不推翻已有用户数据，但不再以旧版本客户端的功能兼容束缚新版本开发。

任何数据实现前必须具备：

- 产品语义冻结。
- 备份、迁移、回滚方案。
- schema version。
- LAN Server 与四端统一升级方案。
- macOS、iOS、Android、Windows 的迁移验证。

v2 Server 应设置最低协议版本。低于最低版本的客户端拒绝同步，而不是在未知关系数据存在时维持部分同步。

## 2. 当前可信基线

| 实体 | 当前状态 | 处理原则 |
|---|---|---|
| `tasks` / `PlannerTask` | 稳定任务主数据 | 不改字段含义。 |
| `modules` / `PlannerTask.module` | 稳定的全局扁平分类 | 保留，不改为项目分支。 |
| `daily_task_placements` | 已有日期、Task、排序、软删除；Server 与多端读取 | Daily Focus 复用候选，不新建同义表。 |
| `projects` / `tasks.project_id` | SQLite 与 Server 已有 | 保留物理表，产品层升级命名为 Space。 |
| `task_canvas_items` | 任务级本地 Canvas | 与 Space 数据永久隔离。 |

## 3. Daily Focus

### 产品语义

每日重点是用户为某一自然日选择并排序的可执行 Task。

### 建议

优先审计复用 `daily_task_placements`，因为其字段结构已满足：

```text
date + task_id + sort_order
```

### 影响与风险

- 已有 Server API、iOS、Android、Windows 读取路径，不能变更字段语义。
- 需要验证跨端排序、软删除、离线冲突与任务日期改变后的展示策略。
- 若新产品语义与旧 DailyBoard 不兼容，应采用兼容层或新增明确实体，不能直接改表名或重解释旧数据。

## 4. Task Step

### 产品语义

Task Step 是一层子级 Task，复用 Task 的标题、日期、状态、编辑和同步能力。

### Schema v2 模型

扩展 `tasks`，不新增关系表：

```text
ALTER TABLE tasks ADD COLUMN parent_task_id TEXT NULL;
ALTER TABLE tasks ADD COLUMN step_order REAL NOT NULL DEFAULT 0;
```

`parent_task_id` 指向父 Task；`step_order` 定义同一父 Task 下的顺序。现有记录均保持 `parent_task_id = NULL`。

### 必须先定义

- 只支持一层父子关系。
- 父状态与进度聚合规则。
- 删除、恢复、移动与孤儿 Task 规则。
- Today、Cycle、Data 的叶子 Task 去重规则。
- Task payload、版本冲突与全端升级顺序。

## 5. Space 与 Space Module

### 产品语义

```text
Space
└── Space Module
    └── Task
```

### Schema v2 模型

物理 `projects` 表保留，产品名称统一为 Space；不新增同义 `spaces` 表。新增一层 Module，并扩展 Task：

```text
space_modules
├── id TEXT PRIMARY KEY
├── project_id TEXT NOT NULL → projects.id
├── name TEXT NOT NULL
├── sort_order REAL NOT NULL DEFAULT 0
├── created_at TEXT NOT NULL
├── updated_at TEXT NOT NULL
└── deleted_at TEXT

tasks
└── space_module_id TEXT NULL → space_modules.id
```

`tasks.project_id` 是 Task 的 Space 根归属，`tasks.space_module_id` 是可选的一层子项目归属。Repository 必须验证 Module 属于同一 `project_id`；一个 Task 最多属于一个 Space 与一个 Space Module。

### Schema v3 完整性约束

不增加字段。通过 SQLite trigger 固化已定义的 `Space → Module → Task → Step` 合同：Module 必须属于 Task 的 Space；Step 仅一层、不能自指，并继承父 Task 的 Space 与 Module。迁移前备份，DDL 与校验置于同一事务；失败则回滚。

### 明确不进入首版

- 无限层级项目树。
- 多 Space Task。
- 任意关系表。
- 自由画布节点持久化。

## 6. Data Timeline

Data Timeline 首版完全派生自现有 Task：

```text
start_date
due_date
status
priority
module
```

不需要 SQLite 迁移。未来有 Space 或 Task Step 后，只扩展查询聚合，不将甘特条持久化为新数据。

## 7. Server 与多端协议

任何新增实体必须：

1. 增加 schema version。
2. 定义拉取、推送、删除、恢复与冲突行为。
3. 发布统一最低 sync protocol version，拒绝未升级客户端的同步请求。
4. 不改变既有 task、module、daily placement payload 的字段含义。
5. 在 macOS、iOS、Android、Windows 各自验证迁移和回滚。

## 8. 实施禁令

在迁移评审通过前，不得：

- 修改 `PlannerTask` 字段语义。
- 删除或重命名已有 SQLite 字段和表。
- 改写 `projects` 的物理表名或既有字段含义。
- 将 `module` 改写为 Space Module。
- 将 TaskCanvas 数据写入 Space。
- 在四端迁移完成前单独上线任一端的写入逻辑。
