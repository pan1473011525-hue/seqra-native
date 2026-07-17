# Seqra 2.0 Space System Design

版本：v2.1 Draft
产品模型来源：[Seqra-2.0-Product-Model-Design.md](Seqra-2.0-Product-Model-Design.md)

## 1. Space 产品定义

Space 是围绕一个大项目组织工作分支、任务和视觉上下文的个人工作空间。

```text
Space
└── Space Module
    └── Task
```

示例：

```text
小马可 IP
├── IP 视频
├── IP 表情包
└── IP 图片
```

Space 是：

- 大项目上下文。
- 子项目与工作分支的观察空间。
- Task 关系的结构化视觉入口。

Space 不是：

- Todo 列表。
- 无限项目树。
- Jira、团队协作平台或审批系统。
- 自由白板。
- `TaskCanvas` 的放大版。

## 2. Space 与 Task

Task 仍是唯一执行单元。Space 不接管 Task 的创建、编辑、完成、删除、恢复或同步生命周期。

正式归属规则：

```text
Inbox / 未归属 Task
或
Space → Space Module → Task
```

首版正式模型中，一个 Task 最多有一个主要 Space Module 归属。旧任务可以继续未归属，不强制补填。

Space 中选中 Task 必须保持：

```text
Space Task
  ↓
AppState.selectedTask
  ↓
Context Panel
```

## 3. Space 与 Cycle

Cycle 是时间维度，Space 是项目上下文维度，Task 是二者共同观察的执行对象：

```text
Cycle：什么时候推进？
Space：属于哪个项目与分支？
Task：具体执行什么？
```

Space 不新建 Cycle 归属，也不重新计算日期范围。当前周期筛选继续使用 `CycleCalculator`。

## 4. 现有 module 与 Project 的边界

### PlannerTask.module

现有 `PlannerTask.module` 是稳定的、全局扁平的工作分类，例如“内容生产”“协同其他部门”“运营管理”。

它可以用于：

- Cycle、Task、Data 的分类与筛选。
- Space 原型阶段的临时节点分组。
- 未归属 Task 的默认观察。

它不能被重新定义成 Space Module。全局模块无法表达“IP 视频属于小马可 IP，而不是另一个项目”。

### 已有 Project 数据

SQLite 和 Server 已存在 `projects` 与 `tasks.project_id`。但 macOS `PlannerTask` 当前未携带 `project_id`，且现有 DTO 写入会输出空 project id。

Schema v2 冻结：保留 `projects` 物理表，并以 Space 作为产品名称。实施前必须先修复 Mac 的 Task 投影和 DTO，随后在四端验证 `project_id` 的读写保真，避免已有关联被空值覆盖。

## 5. 视觉结构规则

Space 默认展示确定的层级关系，而不是任意画布：

```text
Space 标题节点
  ↓
Space Module 节点
  ↓
Task 节点
```

- 连线只代表确定的项目归属。
- 节点位置、缩放、折叠属于视觉状态。
- 不建立无语义的 Task Relation 或自由连接线。
- 不直接复用 `task_canvas_items` 作为 Space 节点数据。

## 6. 生命周期与分期

### 当前原型

当前 macOS Space 只使用 `PlannerTask.module` 和 `SpaceViewState` 做会话级视觉验证：

- 位置、缩放、选中和连线不持久化。
- 不创建 Space 数据。
- 不改变 Task 归属。
- 不修改 SQLite、Repository、Server 或 Sync。

该原型不是最终产品 Space，不应用于定义真实项目归属。

### 正式 Space 前置条件

实现正式 Space 前必须完成：

1. 补齐 `projects / project_id` 在四端的投影、保存与同步保真。
2. 冻结 `Space Module` 的一层结构。
3. 定义 Task 归属、未归属 Task、删除与迁移规则。
4. 实施 SQLite、Repository、Server 与四端统一的 Schema v2 升级。
5. 以最低 sync protocol version 拒绝未升级客户端，而非维持部分同步。

## 7. Canvas 边界

`TaskCanvas` 继续是单个 Task 的本地创作工具。

```text
TaskCanvas = 任务级内容创作
Space      = 项目级上下文观察
```

不得：

- 将 `task_canvas_items` 解释为 Space Node。
- 将 TaskCanvas 元素转换为 Space Module。
- 将临时 Space 连线写入 TaskCanvas 表。
- 以 Space 名义实现自由白板。

## 8. Phase 边界

可先实现：

- Space Route 与 Inspector 联动。
- 使用现有 module 的临时视觉分组。
- 选中、缩放、拖动等会话级交互。

必须先完成迁移设计：

- Space 持久化。
- Space Module。
- Task 正式归属。
- 布局持久化。
- Server 与多端同步。
