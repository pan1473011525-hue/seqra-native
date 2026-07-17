# Seqra 2.0 产品设计文档

版本：v2.1 Draft  
日期：2026-07-15  
产品模型来源：[Seqra-2.0-Product-Model-Design.md](Seqra-2.0-Product-Model-Design.md)

## 1. 产品定位

Seqra 2.0 是本地优先、多端同步的个人工作操作系统。

它不把工作简化为孤立 Todo，而是分别用时间、项目上下文、执行任务和观察数据组织个人工作：

```text
Goal（未来方向）
  ↓
Cycle（时间尺度）
  ↓
Space（大项目上下文）
  ↓
Space Module（子项目 / 工作分支）
  ↓
Task（执行单元）
  ↓
Task Step（任务拆解）
```

Goal 的真实数据模型尚未实现。Task Step、Space Module 与任务归属已冻结为 Schema v2 合同，可在完成统一迁移实施计划后编码。

## 2. 核心页面

### Today

Today 回答：**今天应该做什么？**

Today 是自然日执行工作台。任务进入 Today 的规则是：

```text
task.start <= 今日结束
且
task.end >= 今日开始
```

Today 包含：

- 日期与工作启动信息。
- 今日重点：用户从当天可执行任务中主动选择并排序，不是 Task 属性，也不是优先级。
- 今日任务：当天范围内的独立 Task 或叶子 Task。
- 已完成：默认折叠。
- 本周推进：辅助观察。

Today 不包含小时级时间线。当前 Task 数据没有可靠的小时排程语义。

### Cycle

Cycle 回答：**在什么时间尺度观察推进？**

Cycle 使用固定自然日、周、月、季度、半年、年范围，通过 Task 的现有日期字段观察分布与推进。Cycle 不拥有 Task，也不改变 Task 归属。

### Task

Task 回答：**具体执行什么？**

Task 是唯一执行对象。未来支持一层 Task Step：

```text
Task
└── Task Step
```

Task Step 也是具有状态、日期和排序的执行对象，而不是 note 中的文本清单。拥有 Step 的父 Task 是阶段容器，默认不与其子项在 Today、Cycle、Data 中重复计数。

### Space

Space 回答：**这些工作属于哪个项目和上下文？**

Space 是大项目上下文，例如：

```text
小马可 IP
├── 视频
├── 表情包
└── 图片
```

Space 的首版正式结构限制为：

```text
Space
└── Space Module
    └── Task
```

Space 不是自由白板、无限项目树、Jira 或团队协作平台。现有 `PlannerTask.module` 保持扁平任务分类语义，只能作为过渡期分组，不能直接充当 Space Module。

### Data

Data 回答：**工作如何随着时间推进？**

Data 是任务时间推进观察器，而不是 BI 或统计 Dashboard。首版形态为：

```text
左侧：项目 / 模块、任务卡片摘要、状态
右侧：开始至截止日期的甘特时间轴
```

首版完全复用 Task 的开始、截止、状态、优先级和模块字段。

### Context Panel

Context Panel 是常驻右侧 Inspector，不是独立详情页。

它回答：**当前对象的完整上下文是什么？**

当前承载 Task、Cycle、Space 上下文；未来可承载 Goal。所有 Task 来源均走：

```text
Task
  ↓
AppState.selectedTask
  ↓
Context Panel
```

## 3. 一级导航

```text
Today
Cycle
Task
Space
Data
Settings
```

Goal 在数据模型与交互完成前不作为空壳一级入口。

## 4. 核心原则

- 稳定性 > 数据安全 > 同步可靠性 > 功能增加 > UI 优化。
- UI 必须服从产品语义；好看的错误页面不进入稳定版本。
- Task 是唯一执行单元，Cycle、Space、Data 和 Context Panel 只提供不同观察与组织维度。
- 不改变已有 SQLite、Server 与稳定客户端的字段语义。
- 数据扩展只通过增量迁移、统一协议版本和多端验证进入产品。

## 5. 产品边界

暂不开发：

- 完整日历替代。
- 小时级排程时间线。
- 无限层级项目树。
- 自由白板和无语义关系图。
- 即时聊天、审批、权限、工时与多人协作。
- 复杂 BI 和 AI 自动规划。
