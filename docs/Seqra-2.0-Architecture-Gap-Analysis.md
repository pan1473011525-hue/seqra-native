# Seqra 2.0 Architecture Gap Analysis

版本：v1.0 Frozen
状态：产品模型冻结审查
范围：macOS 当前实现、现有 SQLite / Server / 多端同步契约的影响识别

## 1. 当前实现状态

### 1.1 已成立的基础

当前 macOS 已具备可保留的 Seqra 2.0 UI 壳层：

```text
AppShell
├── Sidebar
├── Route Workspace
└── 常驻 Context Panel
```

当前路由为：`Today`、`Cycle`、`Task`、`Space`、`Settings`。任务选择已统一走：

```text
Task
  ↓
AppState.selectedTask
  ↓
ContextPanelView
```

`CycleCalculator` 已统一 Day、Week、Month、Quarter、Half Year、Year 的自然周期规则；`PlannerStore.taskOverlaps` 已可按任务起止日期筛选任务。

### 1.2 Today 当前行为

- Today 已按任务与今日日期范围重叠筛选 Task。
- `TodayFocusSection` 当前从今日候选任务中按优先级和排序取前三，不是用户主动选择的每日重点。
- Today 仍渲染 `TodayTimelineSection`。
- Today 仍显示 Recent Tasks，页面核心不够聚焦于“今日执行”。
- `daily_task_placements` 已存在，具备日期、任务、排序、软删除语义，并在 macOS、Server、iOS、Android、Windows 的同步读取链路中出现；当前 UI 将其称为 DailyBoard。

### 1.3 Task 当前行为

- `PlannerTask` 是唯一可编辑、可同步的执行对象。
- TaskCard 已连接编辑、状态、删除、Canvas 和 Context Panel。
- 当前不存在父子任务关系、子任务排序、父任务聚合状态或进度规则。
- Context Panel 已有未来 Subtask UI 槽位，但没有真实数据来源。

### 1.4 Space 当前行为

- Space 是一级 Route，能从 Space 节点选择 Task 并打开 Context Panel。
- `SpaceViewState` 只保存会话级节点位置、选中、缩放与布局状态。
- 当前 Space 按 `PlannerTask.module` 生成临时模块簇和连线。
- 当前没有 Space 身份、项目分支、Task 归属或布局持久化。

### 1.5 Data 当前行为

- 没有 `Data` Route、`DataView` 或 Sidebar 一级入口。
- 旧的 `SummaryView` 和 DailyBoard 是 Today 的子页面，不是时间推进观察器。
- 当前没有任务条、时间轴粒度、甘特计算或按项目 / 模块聚合的 Timeline。

### 1.6 已有但未被产品层正确使用的数据

| 已有能力 | 当前状态 | 2.0 结论 |
|---|---|---|
| `daily_task_placements` | 本地表、Server API、多端读取已存在 | 是每日重点的复用候选；不能重造同义表。 |
| `projects` / `tasks.project_id` | SQLite 与 Server schema 已有 | Schema v2 固定为 Space 根；必须先补齐 UI 投影与跨端保真写入。 |
| `modules` / `PlannerTask.module` | 稳定的扁平任务分类 | 保留原义；不能直接变成 Space Module。 |
| `task_canvas_items` | 单任务本地创作画布 | 继续任务级使用；不能作为 Space 节点或关系数据。 |

## 2. 与 Seqra 2.0 产品模型的差异

| 产品模型目标 | 当前实现 | 差异等级 | 结论 |
|---|---|---|---|
| Today 是自然日执行工作台 | 日期重叠筛选已存在 | 中 | 保留筛选，删除时间线与按优先级伪造重点。 |
| 今日重点是用户每日选择 | 重点取优先级前三 | 高 | 改为读取每日 placement 的人工排序。 |
| Task 支持一层 Task Step | 无层级关系 | 高 | 先设计迁移与同步，再实现。 |
| Space 是项目 → 分支 → Task | 按全局 module 临时聚类 | 高 | 当前仅为视觉原型，不是最终 Space 产品模型。 |
| Data 是任务卡片 + 甘特时间轴 | 无 Data Route | 高 | 新建页面与纯派生 Timeline，不应继续复用旧 Summary。 |
| Context Panel 是 Inspector | 已形成固定右栏与 Task 选择链路 | 低 | 保留壳层，重排内容以承接 Task Step、Space、Cycle。 |
| Cycle 是时间观察器 | 已有统一计算与工作台 | 低 | 保留计算和任务范围语义，后续只调整信息层级。 |

## 3. 需要保留的代码与契约

### UI 与状态

- `AppShell` 三栏结构与固定右侧 Context Panel。
- `AppState.selectedTask` 作为跨页面唯一任务选择来源。
- `RouteWorkspaceView` 的 Route 组合边界。
- `TaskCardView` 的编辑、状态更新、删除、Canvas 入口与选择行为。
- `CycleCalculator`、`CycleSelection` 与固定自然周期规则。

### 数据与同步

- `PlannerTask` 当前字段语义与 `PlannerStore` 更新流程。
- `tasks`、`modules`、`daily_task_placements`、`task_canvas_items` 的既有数据。
- Mac SQLite → LAN Server → Mobile SQLite 现有任务同步链路。
- Daily placement 的现有 Server API 与移动端读取契约。
- TaskCanvas 的任务级、非 Space 语义。

## 4. 需要重构的页面与代码边界

### Today

- 将 `TodayFocusSection` 从“优先级前三”改为“每日重点 placement 顺序”。
- 将 Today 主列表限制为自然日范围内的可执行 Task。
- 移除 `TodayTimelineSection` 的页面装配和组件职责。
- 将已完成任务改为折叠区域；本周推进保留为辅助信息。
- 将旧 DailyBoard 从 Today 的平行子页面收敛为 Today 内的“重点管理”能力，前提是语义审计通过。

### Task 与 Context Panel

- Task Workspace 需要为未来一层 Subtask 留出缩进、聚合和筛选边界。
- Context Panel 保留 Inspector 壳层，但其 Task 区域应改为“核心信息 → 属性 → Task Step”，而不是继续累加独立详情卡。
- 不能在 View 中用 note、字符串或临时数组伪造 Subtask。

### Space

- 当前 `module` 簇仅保留为无持久化的视觉验证模式。
- 最终页面需围绕一个选定 Space 展示 `Space → Space Module → Task`，而不是展示全部 PlannerTask。
- 默认连线只表达确定的层级归属；不开发自由白板和任意关系编辑器。

### Data

- 新增独立 `DataRoute` 与 `DataView`。
- 首版 Timeline 直接派生现有 `start`、`end`、`status`、`priority`、`module`。
- Summary 旧逻辑不可直接作为 Data 页面主体；可复用它的统计计算，但不复用其页面结构。

## 5. 需要延期的功能

- Goal 与 Activity 的真实数据模型。
- 跨端持久化 Space、Space Module、Space 节点布局。
- Task Step / Subtask 的真实父子关系。
- 一个 Task 属于多个 Space 的矩阵关系。
- 无限项目树。
- 自由画布、无语义关系线、多人协作、权限、评论、工时。
- 小时级日程与完整日历替代。
- AI 自动规划与复杂 BI。

## 6. 数据迁移风险

### 6.1 Daily Focus / DailyBoard

风险不是缺少表，而是语义和协议：`daily_task_placements` 已被 Server 和多端客户端读取。将其产品名称调整为“每日重点”前，必须确认：

- 它是否只允许放入当天范围内的可执行 Task。
- 现有跨端创建、删除、排序的冲突行为是否足够明确。
- 四端“DailyBoard”迁移 UI 是否能以同一份 placement 正确读取、创建、删除与排序。

禁止创建第二张与其同义的每日重点表。

### 6.2 已有 project_id

`tasks.project_id` 和 `projects` 已存在于 SQLite、Server schema 与任务 API，但 macOS 的 `PlannerTask` 投影未持有 `project_id`，`ServerTaskDTO.from(PlannerTask)` 也固定输出 `project_id: nil`。

因此，把现有 Project 升级为产品层 Space 前有数据丢失与空值覆盖风险。Schema v2 已选择复用该物理表，实施必须先完成以下审计与修复：

- 现存 Project 的真实业务语义和数据量。
- macOS 保存、拉取、推送过程中 `project_id` 是否被清空。
- iOS、Android、Windows 对 `project_id` 的保存与读取行为。
- 不新增同义 Space 表；将 Project 作为 Space 根并补齐全端读写。

### 6.3 Task Step

Task Step 需要父 id、排序、删除级联、父进度聚合和冲突处理。Schema v2 将使用 `tasks.parent_task_id` 与 `tasks.step_order`，并必须在实现前定义：

- 父子删除、恢复与孤儿 Task 规则。
- 父状态与子状态的聚合规则。
- Today、Cycle、Data 的去重查询规则。
- Server payload、schema version 和多端忽略未知实体策略。

### 6.4 Space

Space 已决定复用现有 Project 作为根实体，新增 `space_modules` 与 `tasks.space_module_id`。节点布局与视觉关系应晚于业务归属模型；不能先持久化任意 Canvas 节点。

### 6.5 Data Timeline

Data 首版可完全复用当前 Task 时间字段，不需要数据库变更。风险只在于日期精度、跨日任务、父子 Task 聚合和未来 Space 过滤，需要在查询层统一定义。

## 7. 阶段 0 结论

当前最安全的推进顺序是：

```text
产品模型与现有契约审计
  ↓
Today / Data 的无迁移 UI 重构
  ↓
project_id 保真与 Daily Placement 语义审计
  ↓
Task Step 与 Space Module 的迁移、协议设计
  ↓
跨端增量实现
```

Schema v2 合同已完成设计。下一实施阶段必须以备份、SQLite 迁移、Repository 投影、Server payload、最低协议版本与四端验证的顺序落地，不能只在单端写入新字段。
