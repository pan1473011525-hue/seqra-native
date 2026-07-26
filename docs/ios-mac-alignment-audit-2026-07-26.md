# macOS ↔ iOS 对齐审计

日期：2026-07-26  
范围：`native-mac/Seqra`、`ios/Seqra-iOS`、LAN server（`server/`）。  
目标：以 macOS 2.0 的跨设备工作区为产品基线；保留 macOS 的任务本地文件夹关联及其本地索引，绝不进入 iOS / Android 或 LAN 同步协议。

## 结论

当前不能宣称 iOS 与 macOS 已对齐。跨端任务的核心字段已经大体采用同一 Space → Branch → Task → Step 结构，且 LAN 服务端也支持 protocol v3；但 iOS 工作区有 7 个已跟踪的关键源文件处于未提交删除状态，造成根视图、同步、Today/Daily 数据和相关 UI 全部缺失。此状态首先是构建与数据完整性的 P0，而不是普通功能 gap。

删除文件共 6,931 行：

- `Seqra-iOS/ContentView.swift`
- `Seqra-iOS/Network/SyncService.swift`
- `Seqra-iOS/TodayScreen.swift`
- `Seqra-iOS/AddToDailyBoardSheet.swift`
- `Seqra-iOS/Models/DailyBoardModels.swift`
- `Seqra-iOS/Network/DailyPlacementStore.swift`
- `Seqra-iOS/Network/DailyPlacementMutationStore.swift`

审计未恢复这些未提交删除，避免覆盖工作区所有者的修改。

## 对齐边界（必须冻结）

| 数据域 | 是否跨端同步 | 权威来源 / 说明 |
|---|---:|---|
| Task、Space、Branch、Task Step | 是 | LAN server 的 v3 sync contract |
| Task 的 `cycle_id` | 是 | 任务关联字段；周期展示仍可按日期派生 |
| 任务软删除、版本、修改来源 | 是 | optimistic-lock / 冲突处理的一部分 |
| Daily Focus placement 与排序 | 是 | 独立于任务本体的 `daily_task_placements` |
| macOS 任务关联本地文件夹 | **否** | 仅 `task_folder_links`；路径不可上传、不可下发 |
| macOS 文件夹索引/访问路径 | **否** | 与本机文件系统和权限绑定；不可作为跨端字段 |
| macOS 任务画布、画布图片本地路径 | 否（现状） | `task_canvas_items.image_path` 含本机路径，当前没有安全的跨端资产协议 |
| macOS 任务修订、备份、undo/redo、UI 偏好 | 否 | 本机恢复和体验数据，不是工作区真相 |

### 本地文件夹不变量

1. `PlannerTask`、任一 server DTO、iOS `TaskItem`、Android task model 均不得新增 `folderPath`、bookmark、security-scoped token 或任何本机绝对路径字段。
2. `task_folder_links` 只可通过 macOS `TaskFolderLinkRepository` 访问；任务 pull / push / merge / delete 均不得写入或清理其他任务的关联。
3. Android 后续实现必须将“本地文件夹”作为不支持的设备能力，而不是同步失败、空值覆盖或通用附件字段。

## 功能差异矩阵

| 能力 | macOS | iOS 当前工作区 | 风险 / 处置 |
|---|---|---|---|
| Space → Branch → Task → Step | 已实现 | 模型和 Space/Cycle/Data/Mine 页面仍在；根容器被删除 | P0：恢复根容器与写入链路后验证完整操作 |
| 新建、编辑、搜索、回收站、冲突解决 | 已实现 | 主要实现位于被删除的 `ContentView.swift` | P0：恢复后再做功能回归 |
| Today / Daily Focus | SQLite placement + 离线 mutation 队列 | 依赖的模型、store、mutation store、Today 视图均被删除 | P0：恢复并做多端排序/离线回放验证 |
| 周/月/季度 | 已实现（日期派生 + `cycleID` 保留） | Cycle/Data 页面存在，`cycleID` 模型存在 | P1：恢复根数据流并以同一边界测试 |
| Space/Branch 管理 | 已实现 | `SpaceItem` / `SpaceModuleItem` 本地仅有基本字段 | P1：补实体同步元数据或明确使用 server version 回填 |
| LAN 配对、pull、push、冲突 | 已实现 `ServerConnectionService` | `SyncService.swift` 被删除 | P0：无同步可执行 |
| 任务本地文件夹 | 已实现且持久化于 `task_folder_links` | 不支持（正确） | 保持 macOS-only，纳入契约测试 |
| 任务画布/本地图片 | 已实现 | 无等价数据模型 | P2：暂保持 macOS-only；不可错误同步本机 `image_path` |
| 备份、导入/导出、修订历史 | 已实现 | 无完整等价能力 | P2：不属于最小跨端一致性，但需在产品矩阵中明确平台限制 |

## 数据模型差异

### 已对齐的 Task 核心字段

`id`、title、owner、priority、status、note color、note/description、start/due、created/updated/deleted time、sort order、version、last modified by、Space ID、Branch ID、cycle ID、parent task ID、step order 已在 macOS `PlannerTask`、iOS `TaskItem` 和 server `tasks` 协议中存在等价表示。

### 未对齐或有损字段

| 域 | macOS | iOS | 风险 |
|---|---|---|---|
| Space | `name`、`description`、`color`、软删时间 | `name`、`spaceDescription`、软删时间 | iOS 丢失 `color`；字段名不同，DTO 映射必须显式处理 |
| Space / Branch 同步元数据 | 服务端有 version / modified by，mac DTO 目前传 `version: nil` | SwiftData 模型没有 version、sync status、last modified by | 并发改名/删除不可做乐观锁，存在静默覆盖风险 |
| Cycle | macOS 本地有 `CycleRecord`；Task 的 `cycleID` 可传输 | 只有 Task `cycleID`，无 Cycle 实体 | `cycle_id` 能保存但没有可同步的周期实体 |
| Daily Focus | 任务独立 placement + mutation queue | 相关文件被删除 | 无离线重放与排序一致性 |
| Canvas | 画布文本与本机图片路径 | 无模型 | 路径若误进通用 DTO 会造成跨端无效或隐私泄露 |

## 同步链路差异

| 环节 | macOS | iOS 设计基线（被删除文件中的实现） | 审计判断 |
|---|---|---|---|
| 协议 | `syncProtocolVersion = 3` | 文档标明 v3 | 目标一致 |
| Push | task + spaces + space modules | 预期同一 v3 payload | 需要恢复源文件后以抓包/集成测试确认 |
| Pull | tasks/spaces/modules/daily placements 分开读取 | 预期合并而非清空本地 pending 变更 | P0：当前不可执行 |
| 冲突 | server task version optimistic lock | task-level conflict snapshot 与用户决策 | Task 已有字段，但执行服务被删除 |
| Daily mutation | FIFO、失败停止、成功移除 | 预期相同 | 当前不可执行 |
| Folder link | 不在 DTO / server schema | 不支持 | 正确，必须加回归测试确保永不出现 |

## 缺陷清单

### P0 — iOS 关键同步及根视图文件被删除

位置：`ios/Seqra-iOS` 工作区状态。  
影响：`SeqraApp.swift` 仍引用 `ContentView()`；Sync、Today、Daily 数据类型也被其他页面引用。当前源码状态无法提供完整产品，也无法验证任一同步保证。  
建议：先在不覆盖现有未提交工作前提下恢复或找回这 7 个文件，然后运行构建与跨端协议回归。

### P1 — Space / Branch 不是完整的可冲突同步实体

位置：`native-mac/Seqra/Data/DatabaseModels.swift`、`ios/Seqra-iOS/Seqra-iOS/Models/SpaceModels.swift`、`server/src/routes/sync.js`。  
影响：Task 有版本冲突保护，Space / Branch 没有端到端同等保障；同时编辑名称、移动分支或软删时可能静默覆盖。  
建议：为本地 Space/Branch 持久化 `version`、`lastModifiedBy`、同步状态与 last-synced 信息；push 传 version，pull 应用 server accepted version。

### P1 — Cycle 关系可传输，Cycle 实体不可传输

位置：macOS `CycleRecord` / iOS `TaskItem.cycleID` / server schema。  
影响：任务携带的 `cycle_id` 没有对应的服务端 Cycle 资源和 iOS 实体；跨端 UI 无法可靠解释其含义。  
建议：若周期持续只按日期派生，移除跨端 `cycle_id` 的产品承诺；若要保留，应把 Cycle 纳入 v3/v4 entity 同步与校验。

### P2 — macOS Canvas 含本机路径，未定义跨端资产策略

位置：`native-mac/Seqra/TaskCanvasModels.swift`。  
影响：画布图片的 `imagePath` 不可跨设备解释；未来扩展同步时有路径泄漏风险。  
建议：明确标记 Canvas 为 macOS-only，或后续设计基于内容寻址附件上传的独立同步域；禁止复用 Task DTO。

### P2 — macOS-only 文件夹关联缺少自动化协议护栏

位置：`task_folder_links` 和 TaskFolderLinkRepository 已正确隔离。  
影响：后续 DTO 重构时可能把路径意外带入公共 task payload。  
建议：添加 schema/codec 测试，断言 macOS push JSON 不包含 `folder`、`path`、`bookmark`，且 pull 不改变既有 folder link。

## 验收门槛

1. iOS 恢复完整源集后，模拟器或真机构建通过；当前环境的 simulator runtime 缺失可单独记录，但 Swift 编译必须无错误。
2. Mac 新建 Space、Branch、Task、Step 并设置 `cycleID`，iOS pull 后所有关联一致；iOS 改动后 Mac pull 一致。
3. 同一 Task、Space、Branch 在两端并发编辑，必须出现显式冲突或基于版本的拒绝，不能静默覆盖。
4. Daily Focus 的 add/remove/reorder 在离线后重连回放，两个端按相同 placement ID 与 sort order 收敛。
5. Mac 关联一个本地文件夹后，任何 push/pull/冲突处理/删除恢复都不改变关联；payload 与 server database 均不存在本机路径。
6. Canvas 与备份等 macOS-only 域不出现在 iOS/Android payload 或共享任务字段中。

## 实施结果（2026-07-26）

- 已在 iOS 独立测试分支 `codex/ios-macos-alignment-test` 恢复 7 个误删的已跟踪源文件。
- Mac 设置页的同步已改为真实的双向工作区收敛：任务、Space、Branch、Daily Focus 都会先后推拉并写回本地仓库。
- Mac Task 的 `version` 已改为只接受服务端回填的 optimistic-lock token；本地编辑不再自增 token，避免第二次编辑产生伪冲突。
- iOS 保持“快捷查看端”语义：手动拉取以 Mac/server 为权威快照，完整替换本机任务、Space、Branch 与 Today 队列；手机推送仅提交本次差异，并由服务端版本比较决定接受或冲突。
- 服务端集成验证现已断言 shared schema 和 task sync event 中不可能出现本地 folder/bookmark/path 数据。

验证：`npm --prefix server run verify:v2-sync`、macOS Debug build、iOS “Designed for iPhone/iPad on Mac” Debug build 均通过。常规 iOS Simulator build 仍依赖本机安装 Simulator runtime。
