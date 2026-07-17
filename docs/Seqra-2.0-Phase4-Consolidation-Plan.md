# Seqra 2.0 Phase 4 Consolidation Plan

## 1. Phase 4 产品定位

Phase 4 是 Seqra 2.0 产品整合阶段。

目标是将 Today、Cycle、Space、Task 和 Context Panel 整合成为统一的个人工作系统，统一用户对时间、空间、任务和上下文的理解。

Phase 4 不以新增大量功能为目标，重点是统一体验、收敛架构、明确状态边界，并为未来扩展保留稳定接口。

## 2. 当前系统状态

### Architecture

当前已建立：

- AppShell
- Sidebar
- Route System
- Context Panel

### Time System

- Cycle

Cycle 提供 Day、Week、Month、Quarter、Half Year、Year 六种固定自然周期，用于观察任务的时间推进。

### Workspace System

- Space

Space 是围绕工作主题组织任务、关系和视觉上下文的工作空间。当前 Space 使用会话级临时视觉状态，不进行数据库持久化。

### Execution System

- Task

Task 是统一执行单元，继续由现有 PlannerTask、PlannerStore、Repository 和任务编辑流程负责。

### 当前基础模型

```text
Space
  +
Cycle
  +
Task
  +
Context Panel
```

该基础模型已经成立。Phase 4 的任务是统一这些模块之间的产品体验，而不是重新定义核心领域。

## 3. Phase 4.1 Global UI System Audit

### 目标

建立统一的全局视觉与交互规范，降低 Today、Cycle、Space 和 Task 之间的体验差异。

### Sidebar

检查并统一：

- 一级导航
- 分组
- 命名
- 信息密度
- 当前 Route 与选中状态

Sidebar 继续作为 Today、Cycle、Task、Space、Settings 的统一入口。

### Workspace

检查以下页面的层级、留白、主次关系和窗口适配：

- Today
- Cycle
- Space

Workspace 应优先呈现当前页面的核心工作内容，减少重复的装饰性卡片和 1.x 遗留控制。

### Context Panel

检查并统一：

- 面板宽度
- 信息层级
- 空状态
- 任务选择反馈
- 编辑入口
- 关闭与重新打开行为

所有页面继续遵循：

```text
页面任务
  ↓
AppState.selectedTask
  ↓
ContextPanel
```

### Design Token

统一以下设计 token：

- Corner Radius
- Spacing
- Material
- Status Color
- Typography
- Hover 与 Selection 状态

统一工作只影响 UI 表现，不改变业务模型、数据字段或同步协议。

## 4. Phase 4.2 Context Panel 2.0

### 产品定位

Context Panel 从“任务详情面板”升级为“统一工作上下文面板”。

它是不同一级页面共享的上下文承载区域，当前仍以 selectedTask 为主要驱动状态。

### 未来扩展方向

未来 UI 结构可以承载：

- Task 信息
- Cycle 上下文
- Space 上下文
- Goal
- Activity

### Phase 4 边界

Phase 4 只设计 UI 结构、信息层级和扩展边界，不新增：

- Goal 模型
- Activity 模型
- 数据字段
- 数据库表
- 同步字段

现有任务编辑 Sheet 和 TaskCard 行为必须保持兼容。

## 5. Phase 4.3 Task Workspace Cleanup

### 当前风险

旧 Task 工作区仍存在部分 1.x 控件和页面逻辑，可能增加 RouteWorkspaceView 的维护成本，也可能造成新旧交互语言不一致。

### 收敛目标

逐步建立清晰的任务页面边界，规划拆分：

- TaskWorkspaceView
- TaskFilter
- TaskControls

逐步减少 Legacy 逻辑在 Route 和页面组合层中的暴露。

### 数据边界

Task Workspace Cleanup 只允许进行 View 和状态边界整理，必须保持以下内容不变：

- PlannerTask
- SQLite
- Repository
- Server
- Sync

任务创建、编辑、删除、恢复、排序和同步行为不得因 UI 收敛而改变。

## 6. Phase 4.4 Space Canvas Preparation

本阶段只做准备，不开发 Canvas。

具体边界遵循 [Seqra-2.0-Space-Canvas-Design.md](Seqra-2.0-Space-Canvas-Design.md)。

### Prototype

未来验证：

- 节点
- 布局
- 基础交互
- 空状态

### Interaction

未来验证：

- 拖拽
- 缩放
- 自动整理
- 临时关系展示

### Data Model

未来设计以下概念：

- Node
- Connection
- Layout

### Persistence

未来在产品语义、迁移方案和回滚策略冻结后，评估 SQLite 持久化设计。

### Sync

未来在跨设备语义、冲突策略和协议兼容性确认后，评估多端同步。

当前 Phase 4 不进入 Canvas 数据库实现，不复用 `task_canvas_items` 作为 Space 节点数据。

## 7. Phase 4 数据边界

Phase 4 禁止新增以下字段或模型：

- `space_id`
- `node_id`
- `relationship_id`
- `goal_id`
- `activity_id`

Phase 4 不修改：

- PlannerTask
- SQLite
- Repository
- Server
- Sync

Phase 4 只允许在 macOS SwiftUI UI 层进行产品整合和架构收敛。不得影响 iOS、Android、Windows 稳定版本。

## 8. Phase 4 验收标准

### 产品

- Today、Cycle、Space 定位清晰
- Task 作为统一执行单元
- Context Panel 成为统一上下文入口
- Space 保持工作上下文空间定位
- Cycle 保持时间尺度观察器定位

### 架构

- View 职责清晰
- Route 边界明确
- 状态归属明确
- 页面不直接承担数据层职责
- 无数据库或同步层污染

### 视觉

- 深浅色模式表现一致
- Flat Glass 使用克制
- 圆角和间距统一
- Hover、Selection、Dragging 状态明确
- 符合 macOS 原生窗口和导航习惯

### 技术

- macOS Debug Build 通过
- `git diff --check` 通过
- SQLite、Repository、Server、Sync 无变化
- 无跨平台代码影响
- 每个整合阶段可回滚

## 9. 后续路线

```text
Phase 4 产品整合
        ↓
Phase 5 Space Canvas Prototype
        ↓
未来数据模型设计
        ↓
未来持久化设计
        ↓
未来 Sync 扩展
```

后续任何数据模型、持久化或同步扩展，都必须在产品语义、迁移方案、旧客户端兼容和回滚策略确认后单独立项。
