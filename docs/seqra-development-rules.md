# Seqra 开发规则

版本：v1.0

适用于 Seqra 全平台长期开发。

## 1. 核心原则

Seqra 是一个本地优先、多端同步的个人工作操作系统。

开发优先级：

稳定性 > 数据安全 > 同步可靠性 > 功能增加 > UI优化

任何新功能开发必须保证：

- 已有任务数据安全
- SQLite 数据完整
- Server 同步不中断
- 已发布端版本继续可用

### Seqra 2.0 Schema v2 统一升级例外

当产品模型、迁移方案和四端实施计划均已冻结时，Seqra 2.0 可进行 macOS、iOS、Android、Windows 与 LAN Server 的统一 Schema v2 升级。

- 低于最低 sync protocol version 的客户端不得参与同步；不再为其维持新增能力的功能兼容。
- 该例外不允许删除用户数据、静默改变既有字段含义，或跳过备份、迁移、回滚和四端同步验证。
- 具体合同以 `Seqra-2.0-Database-Migration-Plan.md` 与 `Seqra-2.0-Data-Migration-Impact.md` 为准。

## 2. 数据层规则

### 禁止事项

未经确认禁止：

- 删除已有数据库字段
- 修改已有字段含义
- 重构同步协议
- 替换 SQLite 主数据源
- 破坏旧版本读取能力

### 新功能原则

优先采用：

- 新增字段
- 新增表
- metadata 扩展
- 版本迁移

避免：

- 大规模重构已有模型

## 3. 同步规则

当前架构：

Mac SQLite

↓

LAN Server

↓

Mobile SQLite

任何同步相关修改必须：

1. 保持同一最低协议版本内的同步契约一致
2. 增加 schema_version
3. 提供迁移逻辑
4. 验证四端迁移、回滚与同步行为

禁止：

- 修改 API 返回结构导致旧客户端崩溃
- 修改同步字段语义
- 未测试直接上线

## 4. UI开发规则

Seqra 2.0 采用：

Sidebar + Workspace + Context Panel

开发原则：

- UI重构优先于业务重构
- 优先复用现有业务逻辑
- 页面升级不得影响数据层

## 5. SwiftUI开发规则

macOS优先：

Phase 1：

- Sidebar
- Today Dashboard
- Context Panel

Phase 2：

- Cycle 周期系统

Phase 3：

- Space 空间系统

Phase 4：

- 多端适配

要求：

- 保持组件化
- 避免巨大 View 文件
- 状态管理集中
- 数据请求与UI分离

## 6. 版本开发规则

每个阶段：

必须：

- 可以运行
- 可以构建
- 可以回滚

提交要求：

commit 信息必须说明：

- 修改内容
- 影响范围
- 是否涉及数据库
- 是否涉及同步

## 7. Seqra 2.0 特殊规则

产品核心：

目标 Goal

↓

周期 Cycle

↓

空间 Space

↓

任务 Task

不要把 Seqra 设计成：

- 普通 Todo
- 日历替代品
- Notion复制品
- 项目管理平台

保持：

个人工作操作系统定位。
