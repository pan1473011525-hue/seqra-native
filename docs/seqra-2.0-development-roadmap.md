# Seqra 2.0 Development Roadmap

版本：v2.1 Draft
产品模型来源：[Seqra-2.0-Product-Model-Design.md](Seqra-2.0-Product-Model-Design.md)

## 当前状态

已完成：

- AppShell、Sidebar、Route System、固定 Context Panel。
- Today、Cycle、Task、Space 的 macOS UI 基础页面。
- 固定自然周期与 `CycleCalculator`。
- Space 的会话级视觉原型。
- 全局 UI 组件收敛。

当前不代表 2.0 产品模型已完成。Space、Today Focus、Data 和 Task Step 的产品语义仍需按本路线收敛。

## Phase 0 产品模型冻结

状态：✅ Completed

完成内容：

- Today = 自然日执行工作台。
- 每日重点 = 用户每日主动选择与排序。
- Task Step = 一层真实子级 Task。
- Space = 大项目 → Space Module → Task。
- Data = 任务卡片 + 甘特时间轴的时间观察器。
- Context Panel = 常驻 Inspector。

产物：

- `Seqra-2.0-Product-Model-Design.md`
- `Seqra-2.0-Architecture-Gap-Analysis.md`
- `Seqra-2.0-Data-Migration-Impact.md`
- `Seqra-2.0-Implementation-Roadmap-v2.md`

## Phase 1 产品 UI 重构

状态：⏳ Pending

范围：

- Today 收敛为日期、每日重点、今日任务、已完成、本周推进。
- 移除 Today 小时级时间线。
- 以现有 Task 时间字段建立 Data Timeline 首版。
- 调整 Context Panel 为 Inspector 信息层级。
- Space 在 Schema v2 落地前保持 module 分组原型，不伪造项目归属。

边界：

- 先完成 Today、Data 与 Inspector 的产品 UI 收敛。
- UI 不能绕过 Schema v2 直接写入 Task Step 或 Space 归属。

## Phase 2 Schema v2 实施准备

状态：✅ Completed

范围：

- 审计 `daily_task_placements` 与 Daily Focus 的语义和跨端行为。
- 审计 `projects / project_id` 的现有数据与四端保真路径。
- 冻结 Project 物理表作为 Space 根的产品命名。
- 冻结 Task Step、Space Module、Task 归属与最低协议版本合同。

## Phase 3 Schema v2 数据与同步实施

状态：⏳ Pending

范围：

- SQLite 增量迁移、备份、回滚与 schema version。
- Repository、PlannerTask 投影与 Server Task payload 扩展。
- `space_modules` 同步实体与最低协议版本策略。
- macOS、iOS、Android、Windows 的统一读写、迁移与回滚验证。

## Phase 4 多端产品适配

状态：⏳ Pending

范围：

- 将已验证的 Today Focus、Task Step、Space、Data 模型逐端适配。
- 保持各平台原生 UI，但统一产品定义、时间规则和同步语义。

## 全程约束

- 稳定性 > 数据安全 > 同步可靠性 > 功能增加 > UI 优化。
- 所有新数据能力必须可备份、可迁移、可回滚。
- 不破坏已有任务数据、SQLite、Server 同步与已升级客户端。
- 每个实现阶段必须构建、验证并保留回滚节点。
