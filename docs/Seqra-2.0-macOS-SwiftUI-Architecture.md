# Seqra 2.0 macOS SwiftUI 架构设计

版本：v2.0 Draft

## 1. 架构目标

优先完成 macOS 原生版本。

保持现有业务层：

-   SQLite Repository
-   Sync Service
-   Task Model

重点重构 View 层。

## 2. 页面结构

Root：

AppShell

包含：

-   Sidebar
-   Main Workspace
-   Context Panel

## 3. View拆分

建议：

Views/

-   TodayView
-   CycleView
-   TaskView
-   SpaceView
-   ContextPanelView

Components/

-   TaskCard
-   ProgressCard
-   TimelineView
-   SpaceNode
-   CycleSelector

## 4. 状态管理

建议：

统一使用：

ObservableObject

管理：

-   当前任务
-   当前周期
-   当前空间
-   右侧详情状态

避免页面之间重复请求数据。

## 5. 迁移策略

Phase 1：

只替换 UI。

不修改：

-   SQLite
-   Server
-   Sync

Phase 2：

接入 Cycle。

Phase 3：

接入 Space。

Phase 4：

移动端同步适配。

## 6. 开发原则

-   优先稳定同步。
-   避免一次性大重构。
-   所有新增能力保持向后兼容。
