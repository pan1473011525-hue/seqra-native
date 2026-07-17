# Seqra 2.0 Implementation Roadmap v2

版本：v2.1 Frozen
前置规范：[Seqra-2.0-Product-Model-Design.md](Seqra-2.0-Product-Model-Design.md)

## 当前实施状态（2026-07-16）

- 已完成：Schema v2、macOS SQLite / Repository、Server protocol v2、macOS Today / Task / Space / Cycle / Data / Inspector、iOS Task / Step / Space / Module 核心模型与同步。
- 已验证：macOS Debug Build、iOS Simulator Debug Build、隔离 Server v2 合同测试。
- 未进入：Windows / Android 的 v2 schema 与 UI 迁移；稳定版本保持不变且不得参与 protocol v2 写入。

## P0 产品模型必须项

### P0.1 模型与现有契约冻结

- 确认 Today、Daily Focus、Task Step、Space Module、Data 的产品定义。
- 审计 `daily_task_placements` 的跨端排序与冲突语义。
- 冻结 `projects` 为 Space 根的产品命名，并审计 `project_id` 在 Mac、Server、iOS、Android、Windows 的保真度。
- 冻结 Task Step 的一层限制、父子聚合与删除规则。

交付：产品模型、差距分析、数据迁移影响评估。

### P0.2 无迁移 Today 收敛

- Today 仅展示自然日范围内的可执行 Task。
- 每日重点读取已有 daily placement 的人工顺序。
- 移除小时级时间线。
- 保留本周推进与折叠完成项。

边界：不修改 SQLite、Repository、Server、Sync。

### P0.3 Data Timeline Foundation

- 新增 Data 一级 Route。
- 以 Task 卡片 + 甘特时间条观察推进。
- 基于现有日期字段按 Module 聚合。
- 点击 Task 进入固定 Context Panel。

边界：只读派生 UI，不新增数据模型。

## P1 UI 重构

### P1.1 Context Panel Inspector

- 收敛为核心信息、属性、Task Step 区域、Cycle / Space 上下文。
- 保持 `AppState.selectedTask` 为唯一 Task 上下文入口。
- 不伪造持久化 Subtask。

### P1.2 Task Workspace 准备

- 为未来 Task Step 留出父项、子项缩进、聚合进度和筛选边界。
- 保持现有 Task 编辑、状态、删除与同步流程。

### P1.3 Space 原型收敛

- 清楚标记当前 module 布局为临时观察。
- 不再将临时节点布局误呈现为最终项目结构。
- 保留 Space Route、Task 选择和 Inspector 联动。

## P2 数据迁移

### P2.1 Daily Focus 收敛

- 将现有 placement UI 收敛为 Daily Focus。
- 保持既有 placement 字段语义与跨端排序一致。

### P2.2 Task Step

- 实施 `tasks.parent_task_id` 与 `tasks.step_order` 增量迁移。
- 扩展 Repository、Server、现有 Task 同步 payload 与四端模型。
- 同一 release train 验证四端，再启用写入。

### P2.3 正式 Space

- 将已有 `projects` 作为 Space 根，补齐 `project_id` 的全端投影与保真写入。
- 实施一层 `space_modules` 与 `tasks.space_module_id` 归属。
- 最后再评估布局持久化。

## P3 多端同步与适配

- 增加 schema version、备份、迁移、回滚与冲突策略。
- macOS 完成可用闭环后，依次适配 iOS、Android、Windows。
- 以同步最低协议版本确保所有参与同步的端均完成 Schema v2 升级。
- 对 Task Step、Space Module、Daily Focus 执行跨端离线与冲突测试。

## 禁止跨越的顺序

```text
不能在补齐 project_id 全端保真前写入 Space Module 归属。
不能先做 Subtask UI 写入，再定义关系和同步。
不能先改 DailyBoard 协议，再确认 Focus 兼容。
不能先做多端 UI，再冻结数据契约。
```

## 建议实施顺序

```text
P0.1
  ↓
P0.2 + P0.3
  ↓
P1.1 + P1.2 + P1.3
  ↓
P2.1
  ↓
P2.2 + P2.3
  ↓
P3
```
