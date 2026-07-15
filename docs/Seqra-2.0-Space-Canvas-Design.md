# Seqra 2.0 Space Canvas Design

## 1. Canvas 产品定位

Space Canvas 是 Space 内的视觉组织能力，用于帮助个人观察任务、主题和工作关系。

Space Canvas 不是：

- TaskCanvas 的放大版
- 项目管理系统
- 团队白板工具

Canvas 的价值是提供空间级上下文，而不是增加任务生命周期、协作流程或新的任务数据语义。

## 2. Canvas 与 Space 关系

Space 拥有工作上下文，Canvas 服务于 Space 的视觉组织。

Space 负责：

- 组织当前工作主题
- 展示相关 PlannerTask
- 承载任务之间的临时视觉关系

Canvas 负责：

- 展示节点与连接
- 支持空间内的布局观察
- 为后续空间级交互提供视觉基础

第一阶段 Canvas 仍然是设计和交互预研范围，不进入 SQLite、Repository 或 Sync。

## 3. 数据模型预研

未来可能需要以下 UI/领域概念：

- Node：空间中的视觉节点
- Connection：节点之间的视觉连接
- Layout：节点位置、尺寸和布局模式

这些概念目前仅用于设计讨论，不在当前阶段实现，也不进入 SQLite。

未来数据模型必须先明确：

- 节点是否映射现有 PlannerTask
- 连接是否表达业务关系，还是仅表达视觉关系
- 布局是否属于用户数据，是否需要跨设备同步

在上述问题冻结前，Space Canvas 只能使用会话级内存状态。不得新增 `space_id`、`node_id`、`relationship_id` 或修改 PlannerTask。

## 4. TaskCanvas 关系

TaskCanvas 是任务级本地创作工具，服务于单个任务的内容表达。

Space Canvas 是空间级视觉组织能力，服务于多个任务和工作上下文。

二者数据语义隔离：

- 不复用 `task_canvas_items` 作为 Space 节点数据
- 不将 TaskCanvas 元素转换为 Space 节点
- 不将 Space 临时关系写入 TaskCanvas 数据表
- 不共享未来持久化关系的语义

可以复用交互经验、主题、控件样式和视觉语言，但不能复用数据存储边界。

## 5. 开发阶段规划

Canvas 未来按以下阶段推进：

### 原型阶段

验证节点、连接、布局和空状态的基本空间体验，使用内存状态。

### 交互阶段

验证节点选择、拖动、缩放、自动整理和临时连接展示，保持与 Context Panel 的任务选择协议一致。

### 数据模型阶段

在产品语义冻结后，评估 Node、Connection、Layout 是否需要独立模型，并完成迁移与兼容设计。

### 持久化阶段

只有在数据库方案、回滚策略和旧客户端读取能力确认后，才讨论布局或关系的本地持久化。

### Sync 阶段

只有在跨设备语义、冲突策略和协议兼容性确认后，才讨论 Server 与 Sync 扩展。

当前 Phase 3.3 不实现 Canvas；上述规划仅作为后续设计边界。
