# Seqra 2.0 产品模型收敛设计

版本：v1.0 Frozen
状态：产品模型与 Schema v2 合同已冻结
适用范围：Today、Task、Space、Data 与 Context Panel 的后续开发

## 1. 目的与结论

Seqra 2.0 不能只通过新的页面外观模拟产品升级。Today、Task、Space 与 Data 必须基于一致的工作模型，才能避免把 1.x 的任务列表、统计页和 Canvas 重新包装后继续产生语义冲突。

本规范冻结以下结论：

- Today 是当前自然日的执行工作台，不是任务精选页。
- 每日重点是用户从当天可执行任务中手动确定的优先顺序。
- Task 是实际执行单元；Subtask 是复用 Task 能力形成的一层工作拆解。
- Space 是大项目的上下文根；现有 Project 将升级为产品层的 Space，Space Module 是其下的子项目或工作分支。
- 现有 `PlannerTask.module` 可作为过渡期分组与观察维度，但不能被重新解释为 Space Module。
- Data 是任务推进的时间观察器，以任务卡片与甘特时间轴组合呈现，不是传统 BI 报表。

本规范优先级高于早期文档中关于 Today 时间线、临时 Space 即最终产品结构等相冲突的描述。

## 2. 统一产品关系

```text
Goal（未来方向）
  ↓
Cycle（时间尺度）
  ↓
Space（大项目 / 工作上下文）
  ↓
Space Module（子项目 / 工作分支）
  ↓
Task（执行单元）
  ↓
Subtask（任务拆解，复用 Task 能力）
```

各维度只回答一个问题：

| 概念 | 解决的问题 | 是否承担 Task 生命周期 |
|---|---|---|
| Today | 今天要执行什么 | 否 |
| Cycle | 在哪个时间尺度观察推进 | 否 |
| Space | 这项工作属于哪个大项目和分支 | 否 |
| Task | 具体要完成什么 | 是 |
| Subtask | 任务拆成哪些可执行步骤 | 否，仅服务父 Task 的执行拆解 |
| Data | 工作在时间上如何推进 | 否 |
| Context Panel | 当前对象的详细上下文 | 否 |

## 3. Today 产品模型

### 3.1 页面定位

Today 是每日启动入口，核心是把当天需要推进的工作收敛为一个明确的执行面。

Today 不承担：

- 完整日程时间线。
- 泛用任务库。
- 周期报表。
- 项目结构浏览。

### 3.2 今日任务判定

Today 使用用户设备本地时间的自然日范围，并复用统一的 `CycleCalculator.dayRange()` 规则。

```text
任务开始时间 <= 今日结束
且
任务截止时间 >= 今日开始
```

满足以上范围的可执行 Task 进入今日候选集。默认展示：

1. 进行中与待开始的顶层 Task。
2. 无论是否拥有 Subtask，父 Task 都保留为 Today 的唯一工作对象。
3. 已完成任务作为可折叠的完成区域，不与待执行工作混排。

Task 拥有 Subtask 时，Today 仍展示父 Task。Subtask 只在 Inspector 和 Task Workspace 中展示，用于解释任务如何推进；Subtask 的完成、日期或排序不得让父 Task 从 Today 消失。

### 3.3 每日重点

每日重点是用户对“今日候选集”的主动排序，不是算法自动推荐，也不是 Task 的永久优先级。

```text
自然日
  ↓
每日重点列表（Task ID + 排序）
  ↓
Today 顶部重点区域
```

行为规则：

- 用户只能将当天可执行的顶层 Task 加入每日重点。
- 每日重点支持排序与移除，不会修改 Task 的状态、日期、模块或优先级。
- 重点完成后保留完成状态，直至当天结束或用户主动移除。
- Task 后续被移动到当天范围外时，不应自动改写 Task；Today 重点区域不再将其作为当天执行项展示。

### 3.4 现有 DailyBoard 的复用边界

现有 `daily_task_placements` 已保存：`date`、`task_id`、`sort_order`、创建与软删除信息，且支持按日查询、添加、移除和排序。

因此，Today 的每日重点在 macOS 首版可优先复用该能力，避免创建同义本地表。

同时，现有 LAN Server 已返回 placement，iOS、Android 与 Windows 已读取该列表。复用时必须遵守：

- 复用前先确认 DailyBoard 与“每日重点”的产品语义一致。
- 不修改已有字段含义，不把 DailyBoard 静默改写为新的同步协议。
- 不改变现有 placement 的字段和 API 语义；跨端排序、删除和冲突规则必须先审计，再决定是否需要补充协议。

### 3.5 Today 页面结构

```text
Today
├── 日期与工作启动信息
├── 今日重点（手动选择、可排序）
├── 今日任务（自然日范围内的可执行 Task）
├── 已完成（折叠）
└── 本周推进（辅助观察）
```

移除“今日时间线”。当前任务模型没有可靠的小时级排程语义，展示时间线会制造无效信息密度。

## 4. Task 与 Subtask 模型

### 4.1 定义

Task 是 Seqra 的唯一执行对象。Subtask 不是 note、Checklist 文本或临时 UI 行，而是具有自身标题、状态、日期和排序的子级 Task。

Phase 1 只支持一层拆解：

```text
Task
└── Subtask
```

不支持 Subtask 再嵌套 Subtask，避免在首版引入无限树、聚合循环和复杂同步冲突。

### 4.2 父子任务规则

| 规则 | 说明 |
|---|---|
| 无子任务 Task | 独立执行单元，可进入 Today、Cycle、Data。 |
| 有子任务 Task | 仍是唯一顶层执行对象，仍进入 Today、Cycle、Data。 |
| Subtask | 一层执行步骤，拥有自己的状态、日期和排序，但不进入顶层观察页面。 |
| 父任务状态 | 只由父 Task 自身维护；子任务的完成不能自动完成、隐藏或改写父任务。 |
| 父任务进度 | `已完成子任务 / 子任务总数`。 |
| 父任务日期 | 首版展示子任务日期范围；不强制改写现有父 Task 日期。 |

### 4.3 Context Panel 交互

右侧 Context Panel 是任务拆解的主入口：

```text
TaskCard
  ↓
AppState.selectedTask
  ↓
Context Panel
  ├── 核心任务信息
  ├── 属性
  ├── Subtask 列表
  └── 子任务创建与排序
```

子任务点击后继续遵循统一链路：

```text
Subtask
  ↓
AppState.selectedTask
  ↓
Context Panel
```

Task Workspace 中可将子任务缩进显示；Today、Cycle 与 Data 只展示顶层 Task，避免父子双重计数。

### 4.4 Schema v2 数据合同

Task Step 不新增独立实体，也不改变 Task 的执行语义。Schema v2 直接扩展 `tasks`：

```text
tasks
├── parent_task_id TEXT NULL → tasks.id
└── step_order REAL NOT NULL DEFAULT 0
```

规则：

- 仅允许一层：父 Task → Task Step；Step 不能再拥有子项。
- 现有 Task 回填为空父级，保持独立执行任务。
- 父 Task 的状态始终由其自身维护；子项完成数仅用于显示进度，不能自动回写父状态。
- Today、Cycle、Data 与 Daily Focus 默认只计入顶层 Task；Task Workspace 与 Inspector 可折叠展示父子结构。

该合同需要 SQLite 迁移、Repository 投影、Task payload、Server schema 与四端模型在同一版本发布；不再以旧客户端降级作为产品约束。

## 5. Space 项目上下文模型

### 5.1 Space 的真实定位

Space 是一个大项目或长期工作主题的上下文根。例如：

```text
小马可 IP
├── IP 视频
├── IP 表情包
└── IP 图片
```

它让用户理解“一个大项目由哪些分支构成，以及每个分支正在推进哪些任务”，而不是把全部 Task 平铺成白板。

### 5.2 Space Module

Space Module 是 Space 内的一层子项目或工作分支。例如 `IP 视频`、`IP 表情包`、`IP 图片`。

首版限制为一层，不支持任意深度项目树：

```text
Space
└── Space Module
    └── Task
```

这样可以满足项目拆解与思维导图式观察，同时避免过早变成通用项目管理软件。

### 5.3 现有 PlannerTask.module 的定位

现有 `PlannerTask.module` 保持原有业务含义，例如“内容生产”“协同其他部门”“运营管理”。

它可以用于：

- Task、Cycle、Data 的现有分类与筛选。
- Space 初期的临时视觉分组。
- 没有 Space 归属任务的观察入口。

它不能直接承担 Space Module，因为：

- 它是全局、扁平的任务分类。
- 它不能表达“IP 视频属于小马可 IP，而不是另一个项目”。
- 改写其含义会破坏已有数据与筛选逻辑。

### 5.4 Space 与 Task 的归属规则

正式模型：一个 Task 可没有 Space 归属，或拥有一个主要 Space Module 归属。

```text
Inbox / 未归属 Task
或
Space → Space Module → Task
```

不支持首版中一个 Task 同时属于多个 Space，避免个人工作系统变成多项目矩阵管理工具。

新建任务的后续交互：

```text
任务内容
├── 所属空间（可选）
├── 子项目 / 工作分支（可选，依赖于所属空间）
└── 现有工作模块（保留现有 PlannerTask.module）
```

未归属的旧任务继续可用，不强制迁移或补填。

### 5.5 Space 视觉规则

Space 首版不应是自由白板。它应默认使用可理解的项目结构图：

```text
Space 标题节点
  ↓
Space Module 节点
  ↓
Task 节点
```

连线代表确定的父子归属，而非用户临时画出的无语义关系。节点位置、缩放和折叠可以是视觉状态；Space、Module 与 Task 关系才是产品数据。

## 6. Data Timeline 模型

### 6.1 页面定位

Data 是任务总结与时间推进观察入口，不是传统指标报表或独立任务编辑页。

它要回答：

```text
这些任务在什么时间推进？
哪些项目或模块正在阻塞、并行或即将结束？
```

### 6.2 首版页面结构

```text
Data
├── 时间范围与粒度（Day / Week / Month）
├── 聚合切换（Space、Module、状态）
└── Timeline
    ├── 左侧：项目 / 模块、Task 摘要、状态
    └── 右侧：开始至截止日期的任务条
```

Task 条使用现有 `start`、`end`、`status`、`priority` 与 `module` 计算。点击任务仍进入统一 Context Panel。

### 6.3 分阶段聚合规则

| 数据状态 | 首选分组 |
|---|---|
| Space 尚未持久化 | `PlannerTask.module` |
| Space 已持久化 | Space → Space Module → Task |
| 有 Subtask | 父 Task 可折叠，时间轴仍展示父 Task；子项只作为其执行详情 |

Data 首版不新增 Task 字段、不创建 BI 指标模型、不替代 Cycle。

## 7. 一级导航收敛

建议冻结一级导航为：

```text
Today
Cycle
Task
Space
Data
Settings
```

- Today：当天执行。
- Cycle：时间尺度观察。
- Task：完整任务库与执行管理。
- Space：项目上下文与结构。
- Data：总结与时间推进。
- Settings：应用与本地同步偏好。

Goal 在 Goal 数据模型、迁移和交互准备完成前不作为空壳一级页面加入，避免制造无法执行的产品入口。

## 8. 统一选择与上下文协议

所有可选择的 Task，包括 Today Task、Focus Task、Cycle Task、Space Task、Data Timeline Task 与 Subtask，必须使用同一条状态链路：

```text
Task
  ↓
AppState.selectedTask
  ↓
Context Panel
```

Context Panel 不是独立详情页，也不维护 Task 副本；它只消费 `AppState`、`PlannerStore` 与当前页面上下文。

## 9. 交付分层与数据边界

### 9.1 可先实现，不扩展数据模型

- Today 根据自然日范围展示已有 Task。
- 移除 Today 时间线，保留本周推进。
- Data Timeline 通过现有 Task 日期字段呈现。
- Space 继续用现有 `module` 做临时视觉分组验证。
- Context Panel 预留 Subtask 区域，但不伪造持久化子任务。

### 9.2 必须先完成迁移设计，才能实现

- 跨端每日重点同步。
- Subtask 父子关系。
- 持久化 Space、Space Module 与 Task 归属。
- Space 节点位置和结构关系持久化。
- Goal 与 Activity。

这些能力必须遵守：

- 不删除或改变既有 SQLite 字段含义。
- 使用增量表或新增字段，并提供备份、迁移、回滚。
- 增加 schema version。
- 通过统一 schema / sync protocol version 完成四端升级。
- 验证 macOS、iOS、Android、Windows 的迁移、同步与回滚行为。

## 10. 下一步决策顺序

1. 确认本规范中的 Today、Subtask、Space Module 与 Data 定义。
2. 更新产品设计、Space 设计、数据库迁移计划与开发路线，使其引用本规范。
3. 在不改数据层的范围内重做 Today 与 Data Timeline 的页面信息架构。
4. 单独完成 Subtask 与 Space 持久化的跨端迁移设计评审。
5. 按 Schema v2 合同完成数据层、同步层和四端的统一增量实现。
