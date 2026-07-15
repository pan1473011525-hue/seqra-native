# Seqra 2.0 Cycle System Design

版本：v2.0 Draft

适用阶段：Phase 2 前置设计

## 1. Cycle 产品定位

Cycle 是 Seqra 2.0 的时间组织系统。

Cycle 用于帮助用户从不同时间尺度观察和规划工作，将任务放入明确的时间范围中，形成从长期方向到短期执行的连续视角。

Cycle 不是传统日历替代品，也不是单纯的日期选择器。它服务于个人工作操作系统中的周期规划：

目标 Goal

↓

周期 Cycle

↓

任务 Task

Cycle 的核心价值：

- 观察某个时间范围内的任务分布。
- 判断周期内的工作推进情况。
- 在日、周、月、季度等尺度之间切换。
- 使用同一组任务数据形成不同时间视角。

## 2. Cycle 与 Task 的关系

Task 是实际执行单元，Cycle 是任务的时间组织视角。

第一阶段不为 Task 增加新的周期字段，也不建立新的 Cycle 数据模型。系统根据现有 `PlannerTask` 的 `start`、`end`、`status`、`priority` 和 `module` 等信息，将任务映射到当前选择的周期范围。

关系如下：

```text
Cycle Type + Cycle Date
        ↓
   Cycle Date Range
        ↓
   PlannerTask.start / end
        ↓
 Task Distribution / Progress
```

周期视图应支持：

- 查看周期范围内的任务。
- 按状态、模块和优先级观察任务分布。
- 点击任务进入现有 Context Panel。
- 继续使用现有任务编辑 Sheet。
- 保持任务的创建、编辑、删除、恢复和同步行为不变。

Cycle 不拥有 Task，也不替代 Task。任务仍然是唯一的执行单元。

## 3. 支持周期

Cycle 第一阶段支持以下时间尺度：

- Day：单日周期。
- Week：自然周周期。
- Month：自然月周期。
- Quarter：季度周期。
- Half Year：半年周期。
- Year：年度周期。

周期范围计算要求：

- 使用现有 Calendar 和日期范围逻辑。
- 起止日期保持明确且可复现。
- 切换周期类型时保留当前周期日期的合理对应关系。
- 不把周期页面设计成完整日历网格的替代品。

## 4. Cycle 周期定义规范与第一阶段数据来源

# Cycle 周期定义规范

## 总原则

Seqra 使用固定自然周期。

不使用：

- 滚动周期
- 最近N天
- 系统地区默认周规则
- 财务季度

所有周期必须在 macOS、iOS、Android、Windows 保持一致。

## 今日 Day

定义：

当前自然日。

时间范围：

当天 00:00:00

至

当天 23:59:59

示例：

2026-07-15

表示：

2026年7月15日。

---

## 周 Week

定义：

自然周。

固定规则：

周一开始。

周日结束。

时间范围：

Monday 00:00:00

至

Sunday 23:59:59

示例：

2026年第29周：

2026-07-13（周一）

至

2026-07-19（周日）

重要：

禁止使用系统默认周起始规则。

无论地区设置如何，Seqra 永远采用周一作为一周开始。

---

## 月 Month

定义：

自然月。

范围：

每月1日

至

当月最后一天。

示例：

2026年7月：

2026-07-01

至

2026-07-31

---

## 季度 Quarter

定义：

自然季度。

固定：

Q1：

1月、2月、3月

Q2：

4月、5月、6月

Q3：

7月、8月、9月

Q4：

10月、11月、12月

示例：

2026 Q3：

2026-07-01

至

2026-09-30

禁止：

- 滚动季度
- 最近三个月计算

---

## 半年 Half Year

定义：

自然半年。

固定：

H1：

1月 - 6月

H2：

7月 - 12月

示例：

2026 H2：

2026-07-01

至

2026-12-31

---

## 年 Year

定义：

自然年。

范围：

1月1日

至

12月31日。

示例：

2026年：

2026-01-01

至

2026-12-31

---

# Cycle 计算原则

所有周期均通过任务时间字段计算。

第一阶段：

不新增数据库。

根据：

- 创建时间
- 开始时间
- 截止时间
- 完成时间

进行周期归属计算。

周期仅用于：

- 查看
- 聚合
- 统计

不改变 Task 所属关系。

# Timezone Rule

Seqra 周期计算基于用户设备本地时间。

所有周期：

- Day
- Week
- Month
- Quarter
- Half Year
- Year

均使用设备本地 Calendar 计算。

规则：

- 第一阶段不引入独立用户时区配置。
- 不创建新的 Timezone 数据模型。
- 不修改现有任务数据结构。
- 不影响 SQLite、Server、Sync。

未来：

如果支持多设备跨时区协作，可扩展统一用户主时区。

补充说明：

Seqra 当前定位为个人工作系统，因此：

“今天”

应以用户当前设备所在时区的自然日期为准。

### 第一阶段数据来源

Cycle 第一阶段只使用现有 `PlannerTask` 数据，不新增数据库、不新增字段、不修改 SQLite 结构。

可使用的数据包括：

- `start`：任务开始日期。
- `end`：任务结束日期。
- `status`：任务状态和完成情况。
- `priority`：任务优先级。
- `module`：任务所属模块。
- `order`：任务排序。
- `updatedAt`：任务最近更新时间。

周期任务匹配规则：

```text
task.start <= cycle.end
AND
task.end >= cycle.start
```

已删除任务不参与周期统计。查询和计算应复用 `PlannerStore` 现有能力，避免页面直接访问 SQLite 或 Repository。

本阶段明确禁止：

- 新增 Cycle 表。
- 新增 `cycle_id` 字段。
- 修改 PlannerTask 字段含义。
- 修改 Server 同步协议。
- 为旧客户端增加必须理解的同步字段。

# Cycle代码实现规范（建议）

未来实现应统一周期计算服务。

禁止：

- 在 View 内直接计算周期。
- 在不同平台重复实现周期边界。
- 使用系统地区设置决定周起始日。

建议架构：

`CycleCalculator`

负责：

- `todayRange()`
- `weekRange()`
- `monthRange()`
- `quarterRange()`
- `halfYearRange()`
- `yearRange()`

所有平台调用统一规则。

# AppState 扩展建议

不要使用：

`currentCycleType`

改为：

`selectedCycle`

推荐模型：

```swift
enum CycleType {
    case day
    case week
    case month
    case quarter
    case halfYear
    case year
}
```

后续增加 `CycleSelection`，负责：

- 当前周期类型
- 当前周期日期
- 当前周期范围

以上内容为设计建议，不在本阶段实现。

## 5. 页面结构

Cycle 页面采用：

```text
Cycle Workspace
├── Header
├── Cycle Selector
├── Summary
├── Task Distribution
└── Progress
```

### 5.1 Header

Header 负责：

- 显示当前周期名称和日期范围。
- 显示当前页面上下文。
- 提供新建任务入口。
- 保留搜索、通知和 Context Panel 控制入口。

Header 不承载复杂统计逻辑，统计内容由 Summary 和 Progress 展示。

### 5.2 Cycle Selector

Cycle Selector 负责切换：

- Day
- Week
- Month
- Quarter
- Half Year
- Year

同时提供：

- 上一个周期。
- 下一个周期。
- 回到当前周期。
- 当前周期日期选择。

Selector 应保持 macOS 原生控件习惯，避免做成完整日历应用的复杂导航。

### 5.3 Summary

Summary 展示当前周期的总体状态，例如：

- 周期任务总数。
- 已完成任务数。
- 推进中任务数。
- 待开始任务数。
- 周期完成率。

统计必须基于当前周期筛选后的 `PlannerTask` 集合，不引入独立统计数据源。

### 5.4 Task Distribution

Task Distribution 展示任务在周期中的分布，可按以下维度组织：

- 按日期分布。
- 按状态分布。
- 按模块分布。
- 按优先级分布。

第一阶段优先采用清晰、低装饰的列表、分组或轻量柱状表达，避免引入复杂 BI 仪表盘。

点击任务后，继续使用：

```text
TaskCard
↓
AppState.selectedTask
↓
ContextPanel
```

### 5.5 Progress

Progress 展示当前周期的推进情况，包括：

- 完成率。
- 已完成与未完成任务数量。
- 推进中任务数量。
- 不同周期之间的基本推进对比。

Progress 是周期工作判断工具，不应演变为完整 BI 分析系统。

## 6. AppState 扩展建议

Cycle 页面需要在统一 `AppState` 中管理当前周期状态。

不要使用：

`currentCycleType`

改为：

`selectedCycle`

推荐使用 `CycleType` 表示当前周期类型，并由 `CycleSelection` 统一管理：

- 当前周期类型。
- 当前周期日期。
- 当前周期范围。

状态要求：

- 周期切换由 AppState 统一管理。
- Header、Cycle Selector、Summary、Task Distribution、Progress 使用同一周期状态。
- 路由切换时根据产品需要保留或重置周期状态。
- 不在多个页面重复维护当前周期日期。

当前已有的周期日期状态可以作为迁移基础；`selectedCycle` 和 `CycleSelection` 需要在后续实现阶段单独引入，本设计阶段不实现。

## 7. 后续数据库扩展预留

未来可以根据产品验证结果增加独立 Cycle 数据模型，迁移方案中预留的方向包括：

- `Cycle.id`
- `Cycle.type`
- `Cycle.name`
- `Cycle.start_date`
- `Cycle.end_date`
- Task 与 Cycle 的关联关系。

这些内容仅作为后续设计预留，不属于 Phase 2 前置设计的实现范围。

任何未来数据扩展必须：

- 使用增量迁移。
- 增加 `schema_version`。
- 提供备份、迁移和回滚逻辑。
- 保持旧客户端读取能力。
- 保持 Mac SQLite → LAN Server → Mobile SQLite 链路兼容。
- 验证 Server 返回结构不会导致旧客户端崩溃。

## 8. Phase 2 前置边界

本设计阶段只完成产品和 UI 架构定义：

- 不修改代码。
- 不修改 SQLite。
- 不新增 Cycle 表。
- 不新增 PlannerTask 字段。
- 不修改 Server。
- 不修改同步协议。
- 不影响 iOS、Android 和 Windows 稳定版本。

Cycle 的第一阶段实现应先完成 macOS UI 骨架和现有任务数据映射，再评估是否需要进入数据库扩展阶段。
