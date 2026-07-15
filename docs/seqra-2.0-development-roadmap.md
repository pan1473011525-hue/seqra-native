# Seqra 2.0 Development Roadmap

Seqra 2.0 是以周期规划为时间轴、以空间组织复杂项目、以任务作为执行单元的个人工作操作系统。

路线遵循以下原则：

- 保留现有 SQLite、本地优先、LAN Server 和多端同步架构。
- 优先重构 UI 与交互层，不推翻现有稳定能力。
- 所有数据层扩展采用增量迁移，并保持旧版本可读。
- 每个阶段必须可以运行、可以构建、可以回滚。

## Phase 0 文档与规范建设

状态：✅ Completed

包含：

- 产品设计文档：`Seqra-2.0-Product-Design.md`
- 数据迁移方案：`Seqra-2.0-Database-Migration-Plan.md`
- macOS SwiftUI 架构方案：`Seqra-2.0-macOS-SwiftUI-Architecture.md`
- 全平台开发规范：`seqra-development-rules.md`

阶段结果：

- 明确 Goal → Cycle → Space → Task → Activity 的产品关系。
- 明确 macOS 优先、视图层优先的迁移策略。
- 明确不修改现有 SQLite 结构和 Server 同步协议的 Phase 1 边界。

## Phase 1 UI Architecture Migration

状态：✅ Completed

目标：

建立 Seqra 2.0 macOS UI 基础架构。

完成内容：

- AppShell
- Sidebar
- Route System
- Today Workspace
- Context Panel
- ContentView拆分

复用并保持：

- Main Workspace
- TaskCard
- PlannerStore
- SQLite Repository
- Server 同步服务

实现边界：

- 只替换 UI 和交互组织方式。
- 不修改 SQLite 数据结构。
- 不修改 Server 同步协议。
- 不新增 Goal、Cycle、Space、Activity 数据表。

验收：

- 数据不变。
- 同步不变。
- 原功能正常。
- 现有任务可以继续查看、编辑、删除、恢复和同步。
- macOS App 可以构建、运行并回滚到现有 UI。

## Phase 2 Cycle System

状态：🚧 In Progress

目标：

建立周期管理能力，以周期组织任务和目标，而不是替代传统日历。

支持：

- 日
- 周
- 月
- 季度
- 半年
- 年

阶段重点：

- 建立 `CycleSelector` 和周期视图层。
- 支持任务按不同时间尺度观察。
- 优先复用现有周期筛选与日期导航逻辑。
- 如涉及数据扩展，必须采用可回滚的增量迁移。

## Phase 2.1 Cycle Foundation

状态：✅ Completed

完成：

- `CycleType`
- `CycleSelection`
- `CycleCalculator`
- `CycleView` 基础页面
- AppState `selectedCycle`

## Phase 2.2 Cycle Workspace

状态：✅ Completed

完成：

- Cycle 任务分组
- Cycle Progress
- Module Distribution
- Context Panel 任务联动

## Phase 2.3 Cycle Refinement

状态：🚧 Ready to start

## Phase 3 Space System

目标：

将现有 Canvas 升级为 Space，成为复杂项目的视觉工作区。

包含：

- 项目空间
- 节点关系
- 任务关联
- 项目结构展示
- 目标拆解

阶段重点：

- 保留现有 Canvas 能力和任务关联能力。
- 使用 `SpaceView`、`SpaceNode` 等组件化视图。
- Space 不替代 Task，任务仍是实际执行单元。
- 不破坏现有 Canvas 数据和旧版本读取能力。

## Phase 4 Data Extension

目标：

在现有数据模型基础上逐步增加 2.0 核心概念：

- Goal
- Cycle
- Activity

扩展原则：

- 保持迁移兼容。
- 优先新增字段、新增表或 metadata 扩展。
- 增加 `schema_version`。
- 提供备份、迁移和回滚逻辑。
- 验证旧客户端忽略未知字段时仍能正常工作。

同步约束：

- 保持 Mac SQLite → LAN Server → Mobile SQLite 链路不变。
- 不修改已有同步字段语义。
- 不修改 API 返回结构导致旧客户端崩溃。

## Phase 5 Multi-platform Adaptation

目标：

将经过 macOS 验证的 Seqra 2.0 产品能力逐步适配到：

- iOS
- Android
- Windows

适配原则：

- 先保证数据模型和同步协议兼容，再进行平台 UI 适配。
- 保持各平台原有稳定版本可用。
- 复用统一的任务、周期、空间和活动语义。
- 不要求各平台使用相同的 UI 技术，但保持核心交互和数据含义一致。

完成后检查：

- docs 格式正确。
- Git 状态清晰。
- macOS、iOS、Android、Windows 均能构建或通过对应平台验证。
- 旧客户端仍可读取旧数据。
- LAN Server 同步链路保持兼容。
