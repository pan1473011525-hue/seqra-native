# Seqra 2.0 Space System Design

版本：v2.0 Draft

适用阶段：Phase 3 前置设计

## Space 产品定义

Space 是围绕工作主题组织任务、关系和视觉上下文的个人工作空间。

Space 是：

- 工作上下文空间。
- 视觉组织空间。
- 任务关系观察空间。

Space 不是：

- Todo 列表。
- 完整项目管理系统。
- 团队协作平台。

Phase 3 不引入以下团队管理能力：

- 成员。
- 权限。
- 审批。
- 评论。
- 工时管理。

## 1. Space 产品定位

Space 是 Seqra 2.0 用于组织复杂工作的视觉工作区。

Space 不只是一个页面容器，也不是普通项目管理看板。它用于把项目目标、工作模块、任务关系和视觉结构放在同一个可探索的空间中。

产品关系：

```text
Goal
  ↓
Cycle
  ↓
Space
  ↓
Task
```

Space 的核心价值：

- 展示复杂项目的结构。
- 组织目标、模块和任务之间的关系。
- 让用户从空间视角理解工作，而不是只查看任务列表。
- 为任务提供上下文，但不替代任务执行页面。

Space 不应被设计成：

- 普通 Todo 列表。
- 传统日历替代品。
- Notion 页面复制品。
- 复杂 BI 报表。
- 强制所有任务进入的项目容器。

## 2. Space 与 Task 的关系

Task 是 Seqra 的实际执行单元，Space 是任务的空间组织视角。

Space 可以展示、聚合和关联任务，但不拥有 Task 的生命周期。任务的创建、编辑、完成、删除、恢复和同步仍由现有任务系统负责。

关系如下：

```text
Space
  ↓
Space Nodes / Relationships
  ↓
PlannerTask
  ↓
TaskCard / ContextPanel / Task Editor
```

第一阶段设计原则：

- 不修改 `PlannerTask` 字段含义。
- 不要求第一阶段为任务增加 `space_id`。
- 不复制任务数据到 Space 专属数据源。
- Space 中点击任务时，继续复用 `AppState.selectedTask` 和 Context Panel。
- Space 只保存空间结构或本地视觉关系的设计预留，不改变 Task 的实际归属。

## Phase 3.1 Space 入口流程

Space 必须作为 AppShell 的一级导航存在，不是隐藏入口，也不是 Canvas 的附属页面。

```text
Sidebar
  ↓
Space Route
  ↓
SpaceView
  ↓
PlannerTask 展示
  ↓
AppState.selectedTask
  ↓
ContextPanel
```

入口边界要求：

- Sidebar 显示 Space 一级入口。
- Space 通过统一 Route 进入独立 `SpaceView`。
- `SpaceView` 负责空间工作区和任务展示，不直接承担数据库访问。
- Space 中的任务点击统一写入 `AppState.selectedTask`。
- Context Panel 负责展示任务上下文，继续复用现有编辑入口。
- 进入 Space 不应自动打开或替换任务级 `TaskCanvasView`。

## 3. Space 与 Cycle 的关系

Cycle 和 Space 是两个互补的观察维度：

- Cycle 负责时间尺度。
- Space 负责空间结构。
- Task 是两个维度共同观察的执行单元。

```text
Cycle：什么时候推进？
Space：在哪里组织？
Task：具体执行什么？
```

同一组任务可以：

- 在 Cycle 页面中按 Day、Week、Month、Quarter、Half Year、Year 观察。
- 在 Space 页面中按项目结构、节点关系和模块位置观察。
- 从任一页面进入同一个 Context Panel。

Space 不重新计算 Cycle，也不创建独立的周期归属关系。周期范围仍由统一 `CycleCalculator` 计算，Space 仅在需要时使用当前周期结果进行筛选或高亮。

## Task Context Integration

所有 Seqra 一级页面必须遵循统一任务选择协议：

```text
页面任务
  ↓
AppState.selectedTask
  ↓
ContextPanel
```

| 页面 | 任务来源 | 状态 | 上下文 |
|---|---|---|---|
| Today | Today 任务区域 | `selectedTask` | ContextPanel |
| Cycle | `CycleTaskList` | `selectedTask` | ContextPanel |
| Space | Space 任务节点 | `selectedTask` | ContextPanel |

要求：

- 页面不得维护独立的任务上下文副本作为主状态。
- 任务选择不得绕过 `AppState.selectedTask` 直接打开另一套详情系统。
- 后续新增一级页面必须遵守该协议。
- Context Panel 的关闭、重新打开和编辑行为保持跨页面一致。

## 4. Canvas 在 Seqra 2.0 中的位置

Seqra 2.0 将原 Canvas 升级为 Space 的视觉基础，但 Canvas 与 Space 不是完全同义的概念。

当前 macOS `TaskCanvas` 的定位是：

- 绑定单个任务。
- 用于文字、图片、灵感草稿和临时排版。
- 属于本地任务创作数据。
- 使用 `task_canvas_items` 和现有 `TaskCanvasRepository`。
- Canvas 内容不进入 Server、LAN、JSON 导入导出或多端同步。

Phase 3 的 Space 定位是：

- 面向项目或复杂工作主题。
- 展示多个节点、模块和任务关系。
- 支持画布视图、列表视图、甘特视图或日历视图等空间观察方式的后续扩展。
- 通过任务关联提供执行上下文。

因此：

```text
TaskCanvas = 任务级本地创作画布
Space      = 项目级视觉工作空间
```

不能简单地把现有 `TaskCanvasView` 重命名为 `SpaceView`，也不能把任务级 Canvas 数据直接解释为空间节点数据。

## 5. 第一阶段是否复用现有 TaskCanvas

结论：复用现有能力，不直接复用现有数据语义。

可以复用：

- Canvas 的画布平移与缩放交互。
- 文字和图片元素的本地编辑能力。
- `TaskCanvasItem` 的视觉元素基础结构。
- `TaskCanvasRepository` 的本地持久化经验。
- `CanvasAssetService` 的本地素材管理能力。
- 现有 macOS Flat Glass 控件和 Canvas 主题。
- 任务卡片进入 Canvas 的已有入口行为。

不应直接复用：

- 将 `task_canvas_items` 当作 Space 节点表。
- 将单个 `task_id` 解释为空间项目归属。
- 将 Canvas 内容加入 LAN Server 或 Sync payload。
- 用 TaskCanvas 的任务级生命周期替代 Space 生命周期。
- 在没有迁移设计的情况下改变现有 Canvas 字段含义。

Phase 3.1 复用原则：

允许：

- 复用 `TaskCanvas` 的交互经验。
- 复用 Canvas 主题。
- 复用现有控件样式。
- 复用现有视觉语言。

禁止：

- 直接复用 `task_canvas_items` 作为 Space 节点数据。
- 将 `TaskCanvas` 元素转换为 Space 节点。
- 将 Space 临时关系写入 `task_canvas_items` 数据表。

明确区分：

```text
TaskCanvas  = 任务级本地创作工具
Space Canvas = 未来项目级视觉组织能力
```

二者数据语义独立。Phase 3.1 先建立 Space UI 壳层和只读结构展示，再逐步验证节点、关系和任务关联模型。

## 6. Space 生命周期

Phase 3 第一阶段不对 Space 进行数据库持久化。

Space 初期定位为：

- UI 工作空间。
- 任务组织视图。
- 视觉关系展示。

生命周期设计：

### 第一阶段：会话级临时 Space

- 用户进入 Space 路由时，创建当前会话使用的内存工作区。
- 工作区内容由现有 `PlannerTask`、任务级 Canvas 内容和预览结构组成。
- 节点位置、筛选状态、缩放比例和临时关系只存在于当前 UI 会话。
- Space 中的任务选择继续写入 `AppState.selectedTask`，由 Context Panel 展示任务上下文。
- 离开 Space 页面时，可以保留当前会话内的临时 UI 状态，但不承诺重启后恢复。
- 应用重启后，未持久化的 Space 布局、临时关系和视图状态全部重新生成。

### 生命周期边界

- Space UI 生命周期不等于 Task 生命周期。
- 删除、完成或编辑 Task 时，必须复用现有 `PlannerStore` 和任务编辑逻辑。
- Space 不负责创建、删除、恢复或同步 Task。
- Space 不改变 Task 的 `start`、`end`、`status`、`module` 或其他既有字段含义。
- Space 不把临时节点关系写入 `task_canvas_items`。
- Space 不因进入或离开页面而创建数据库记录。

### 后续持久化方向

只有在 Space 产品交互完成验证后，才评估持久化模型。未来持久化必须单独定义：

- Space 的身份和基本信息。
- Space 节点和节点类型。
- 节点位置、尺寸和显示状态。
- 节点关系及其语义。
- Space 与 Task 的关联方式。

上述内容属于后续数据库设计，不属于 Phase 3 第一阶段实现范围。

## 7. 是否需要数据库扩展

Phase 3 前置设计和第一阶段 UI 实现：不需要数据库扩展。

第一阶段可以使用：

- 现有 `PlannerTask`。
- 现有 TaskCanvas 本地数据作为任务级内容入口。
- 临时的内存状态或预览数据展示 Space UI 结构。
- 现有 Repository 的读取能力。

第一阶段禁止：

- 新增 Space 表。
- 新增 `space_id`、`node_id` 或 `relationship_id` 字段。
- 修改已有 `task_canvas_items` 字段含义。
- 将 Canvas 或 Space 数据加入同步协议。

未来如果产品验证需要持久化 Space，可以在 Phase 4 以增量迁移方式预留：

- `Space`：空间基本信息。
- `SpaceNode`：节点位置、类型和显示信息。
- `SpaceRelationship`：节点之间的关系。
- Task 与 Space 的关联 metadata 或关联表。

任何数据库扩展必须：

- 增加 `schema_version`。
- 提供备份、迁移和回滚逻辑。
- 保持旧客户端读取能力。
- 保持 Mac SQLite → LAN Server → Mobile SQLite 链路兼容。
- 验证旧客户端忽略未知字段时仍可正常工作。

## 8. Phase 3 开发边界

### Phase 3.1 验收范围

Phase 3.1 只实现 Space 的 macOS UI 基础能力。

必须：

- Sidebar Space 入口。
- Space Route。
- `SpaceView`。
- `PlannerTask` 只读展示。
- 内存级节点布局。
- Context Panel 联动。

禁止：

- Space 持久化。
- `space_id`。
- `node_id`。
- `relationship_id`。
- Goal。
- Activity。
- Sync 扩展。
- 多端协作。

### Phase 3 只允许

- macOS Space UI 开发。
- 建立 `SpaceView` 页面边界。
- 建立 Canvas、List、关系视图等视图模式的扩展接口。
- 复用现有 TaskCanvas 的本地交互经验。
- 复用 `PlannerTask` 展示任务节点。
- 复用 `AppState.selectedTask` 驱动 Context Panel。
- 在内存中验证节点布局、任务关联和空间导航。

### Phase 3 暂不实现

- Space 数据库模型。
- Goal、Activity 数据模型。
- Task 的 `space_id` 或 `cycle_id` 字段。
- Space 与 Canvas 的跨设备同步。
- iOS、Android、Windows Space UI。
- Server API 或同步协议扩展。
- 复杂多人协作、权限和评论系统。
- AI 自动布局或自动规划。

### Phase 3 验收原则

- Today、Cycle、Task 现有功能不受影响。
- Cycle 仍使用 `CycleCalculator` 作为唯一周期计算来源。
- Space 中的任务点击仍进入统一 Context Panel。
- 现有 TaskCanvas 数据可以继续读取和编辑。
- SQLite、Repository、Server 和 Sync 行为不变。
- macOS Debug Build 可以通过。
- Space UI 可以回滚，不留下不可逆的数据迁移。

## 9. 数据与同步边界

当前明确规则：

```text
Mac SQLite
├── PlannerTask：工作任务数据
├── task_canvas_items：任务级本地 Canvas 数据
└── Space：Phase 3 第一阶段仅为 UI / 内存结构

LAN Server
└── 不接收 Canvas 或 Space payload

Mobile SQLite
└── 不因 Phase 3 macOS UI 开发而改变
```

Space 的产品演进不得破坏本地优先架构、既有任务数据和已发布端稳定版本。
