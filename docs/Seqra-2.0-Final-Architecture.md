# Seqra 2.0 Final Architecture

版本：v2.0 Frozen  
状态：Schema v2、同步协议与 macOS / iOS 实施合同  
适用范围：Seqra 2.0 第一阶段（macOS 主实现、iOS 配套实现）

## 1. 决策

Seqra 2.0 以“个人工作操作系统”替代 1.x 的任务列表中心模型。Task 是唯一执行对象；Today、Cycle、Space、Data 与 Inspector 都是围绕 Task 的不同观察和操作入口。

```text
Today ────── 每天应该推进什么
Cycle ────── 在哪个自然时间尺度观察推进
Space ────── 工作属于哪个项目与分支
Task ─────── 具体要执行什么
Task Step ── 如何拆解执行
Data ─────── 工作如何随时间推进
Inspector ── 当前对象的统一上下文
```

本文件优先于早期 Phase 1–4 中与本模型冲突的临时 Space Canvas、Today 时间线与 Dashboard 化页面定义。

## 2. 最终领域模型

### 2.1 产品实体与物理存储

| 产品实体 | SQLite / Server 物理实体 | 说明 |
|---|---|---|
| Space | `projects` | 保留已有物理表和 id，产品 UI、Repository API 与文档统一使用 Space。 |
| Space Module | `space_modules` | 每个 Space 仅一层工作分支。 |
| Task | `tasks` | 唯一执行对象。 |
| Task Step | `tasks.parent_task_id + tasks.step_order` | Task 的一层子级，不建立重复的 `task_steps` 表。 |
| Daily Focus | `daily_task_placements` | 复用日期、Task、排序的独立关系，产品名称改为“每日重点”。 |
| Cycle | 派生查询 | 固定自然周期，不持久化为 Task 归属。 |
| Data Timeline | 派生查询 | 由 Task 日期与状态生成，不持久化甘特条。 |

用自关联 Task 表表达 Task Step，避免两套执行实体、同步 payload 和统计规则。它符合“Task 是唯一执行对象”的产品原则。

### 2.2 关系与约束

```text
Space (projects)
  └─ Space Module (space_modules)
       └─ Task (tasks.project_id + tasks.space_module_id)
            └─ Task Step (tasks.parent_task_id)
```

- 一个 Task 至多属于一个 Space 与一个 Space Module。
- `space_module_id` 非空时，必须属于该 Task 的 `project_id`。
- Task Step 只允许一层：父 Task 可有 Step，Step 不能再有子项。
- 父 Task 是唯一顶层执行对象；Task Step 仅表达其内部拆解。Today、Cycle、Data 与 Daily Focus 只计父 Task，避免子项重复计数或反向影响父任务状态。
- 没有 Space 的 Task 属于 Inbox / 未归属任务；不强制迁移旧数据。
- `PlannerTask.module` 继续是全局扁平工作分类，不等同于 Space Module。

## 3. 页面与状态架构

### 3.1 固定应用骨架

```text
Sidebar (常驻一级导航)
  + Workspace
  + Context Inspector (常驻右侧)
```

一级 Route：Today、Cycle、Task、Space、Data、Settings。

Inspector 只读取选中对象与 Store / Repository 投影，不直接访问 SQLite 或网络：

```text
Task / Task Step / Space / Cycle
  ↓
AppState.selectedObject
  ↓
Context Inspector
```

`selectedTask` 在过渡期保留兼容，Schema v2 完成后升级为带对象类型的 `selectedObject`，不创建独立详情页。

### 3.2 页面职责

| 页面 | 核心问题 | 只读 / 写入边界 |
|---|---|---|
| Today | 今天应该做什么？ | 每日重点可写；今日候选由任务日期派生。 |
| Task | 具体执行什么？ | Task、Step 创建、编辑、排序与状态更新。 |
| Space | 工作属于哪个项目与分支？ | Space / Module 管理，结构化关系展示。 |
| Cycle | 在哪个自然周期观察推进？ | 仅日期范围与聚合观察。 |
| Data | 工作如何随时间推进？ | 只读卡片 + 甘特时间轴。 |
| Inspector | 当前对象有哪些可操作上下文？ | 统一入口，承载 Task / Step / Space / Cycle。 |

Today 的任务范围固定为本地设备自然日：

```text
task.start_date <= today.end
AND task.due_date >= today.start
```

Today 顶部每日重点必须来自用户主动维护的 `daily_task_placements` 排序，不能由优先级或算法生成。小时级时间线不进入 2.0。

## 4. Schema v2

### 4.1 版本

- 本地 schema version：`3`
- Server schema version：`4`
- 最低同步协议：`2`
- 启用写入的前提：macOS 与 iOS 均完成 v2 数据迁移和 protocol v2 支持。

Server 在收到低版本客户端同步请求时必须返回明确的升级错误，不允许静默丢失 `parent_task_id`、`step_order`、`project_id`、`space_module_id` 或 Space Module 数据。

### 4.2 增量结构

```sql
CREATE TABLE space_modules (
  id TEXT PRIMARY KEY,
  project_id TEXT NOT NULL,
  name TEXT NOT NULL,
  sort_order REAL NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  FOREIGN KEY(project_id) REFERENCES projects(id)
);

ALTER TABLE tasks ADD COLUMN parent_task_id TEXT;
ALTER TABLE tasks ADD COLUMN step_order REAL NOT NULL DEFAULT 0;
ALTER TABLE tasks ADD COLUMN space_module_id TEXT;

CREATE INDEX idx_tasks_parent_order
  ON tasks(parent_task_id, step_order, deleted_at);
CREATE INDEX idx_tasks_space_module
  ON tasks(space_module_id, deleted_at);
CREATE INDEX idx_space_modules_project
  ON space_modules(project_id, sort_order, deleted_at);
```

完整性策略：

- SQLite 外键开启；Schema v3 trigger、Repository 与 Server 共同验证 Module 属于 Task 的 Space。
- Schema v3 trigger 拒绝自身引用、循环 / 超过一层的 Task Step，以及 Step 与父 Task 的 Space / Module 不一致。
- Space 或 Module 删除采用软删除；Task 归属清理行为必须在同一事务中执行并记录 sync event。

### 4.3 迁移与回滚

```text
关闭写入窗口
  ↓
创建带时间戳的 SQLite 备份
  ↓
BEGIN IMMEDIATE
  ↓
执行 v2 DDL / 初始化 metadata / 建索引
  ↓
校验 schema、旧任务回填、project_id 保真
  ↓
COMMIT
  ↓
允许 protocol v2 同步
```

- 任一校验失败必须 `ROLLBACK`，保留迁移前数据库不变。
- 同步前失败可由本地备份完整恢复；已经同步 v2 数据后，回滚采用恢复备份并重新同步，不允许伪造降级 DDL。
- 每端首次迁移都必须记录 `schema_version`、迁移时间与备份位置。

## 5. Repository 与同步合同

### 5.1 Repository

Repository 是唯一的数据访问层。新增能力：

- `loadSpaces()`、`saveSpace()`、`loadSpaceModules(spaceID:)`。
- `loadTaskTree()`、`saveTaskStep()`、`reorderTaskSteps()`。
- `tasksOverlapping(range:leafOnly:)`、`tasks(inSpace:module:)`。
- 对 `project_id`、`space_module_id`、`parent_task_id`、`step_order` 的完整投影。

View 不直接写 SQL；PlannerStore 持有任务、Space 与 Module 的可观察投影。

### 5.2 同步 payload

Task v2 payload 必须稳定包含：

```json
{
  "id": "…",
  "project_id": "… | null",
  "space_module_id": "… | null",
  "parent_task_id": "… | null",
  "step_order": 0
}
```

新增 Space Module payload，包含 id、project_id、name、sort_order、创建 / 更新 / 删除时间。同步变更流必须同时返回 Task、Space 与 Space Module；所有实体使用软删除和版本冲突策略。

Daily Focus 继续使用既有 placement 字段与 API 语义。仅更换产品文案，不创建第二张同义表。

## 6. 客户端实施顺序

### Phase A — 数据安全与协议

1. macOS 迁移框架、PlannerTask / DTO / Repository 贯通。
2. Server schema、protocol v2 gate、Space Module 与 Task v2 sync。
3. macOS 对真实 Space、Task Step 写入闭环并测试迁移。
4. iOS 本地模型、迁移、DTO、同步与核心体验。

### Phase B — 产品 UI

1. macOS Today、Task、Space、Data、Inspector 使用真实 v2 数据。
2. macOS 视觉结构对齐确认概念图：常驻 Sidebar / Inspector、低密度、项目结构连线、非 Dashboard。
3. iOS 交付 Task、Step、Today、Space 核心移动端路径。

### Phase C — 后续平台

Windows 与 Android 在稳定版本上保持现状。它们在独立迁移阶段通过同一 schema / protocol 合同升级，不与本阶段混改。

## 7. 移除或替换的旧逻辑

- 移除 Today 小时级时间线与“最近任务”作为主内容。
- 用真实 Space / Space Module 取代以全局 `module` 伪装项目结构的原型。
- 移除 macOS 任务投影和 Server DTO 写入中丢弃 `project_id` 的路径。
- 移除随机 Space 节点、自由连线和把 TaskCanvas 当作 Space 数据源的任何入口。
- 将 `DailyBoard` 逐步迁移为 Daily Focus 的产品命名；旧数据库表与同步字段保持不变。
- 用 Inspector 替代右侧独立详情页思路；保留 Edit Sheet 作为编辑操作，不作为导航目的地。

## 8. 验收门

只有全部通过才进入发布候选：

- macOS 与 iOS 均可从 v1 数据库完成可恢复的 v2 迁移。
- 同一 Task 的 Space、Module、Step 与 Daily Focus 在 macOS、iOS、Server 间不丢失。
- Task Step 的完成、日期或排序变更不改变父 Task 的状态、Today 可见性或 Daily Focus 占位；顶层 Task 在 Today、Cycle、Data 中只计一次。
- macOS 页面结构与已确认概念图一致：Sidebar + Workspace + 常驻 Inspector。
- Today、Task、Space、Data 各自只突出一个核心信息，不重新退化为 Dashboard 或泛用 Todo。
- 低协议版本明确被拒绝同步，错误提示可操作。

## 9. 风险与暂停条件

必须暂停并人工决策的唯一情况：

1. 迁移校验发现已存在的 `project_id` / Task 数据无法无损解释或复制。
2. Server 已同步的 v2 写入无法通过备份恢复，或会造成不可逆损坏。
3. iOS / macOS 对同一实体的冲突语义无法达成确定、可测试的收敛规则。

其他问题（旧 UI、旧命名、视觉偏差、可重构代码）由实施阶段自动修正，不构成暂停理由。
