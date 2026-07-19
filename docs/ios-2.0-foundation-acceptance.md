# Seqra iOS 2.0 底层验收报告

验收人：Kimi ｜ 日期：2026-07-18 ｜ 验收对象：Codex 交付的 iOS 2.0 底层（交接文档 `ios-2.0-foundation-handoff.md`）

## 总结论

底层设计真实落地，但交付时**无法编译**（2 处错误），验收中已修复，当前 `xcodebuild` **BUILD SUCCEEDED**。双端可互通（space/branch/step 同构互推互拉），同步冲突提示 UI 真实存在。mac 端同步协议不含 `cycle_id`，是已知不对称，需在 mac 端补齐。

## 逐项验收

| 验收项 | 结论 | 证据 |
|---|---|---|
| TaskItem 五个 2.0 字段持久化 | ✅ 属实 | `TaskModels.swift:27-35` |
| 任务扁平 module 不持久化 | ✅ 属实（shim 已在接手第一步删除） | — |
| syncProtocolVersion=3 / modelRevision=3 | ✅ 属实 | `SyncService.swift:67-70` |
| cycle_id 推送→落库→拉回链路 | ✅ 完整（iOS⇄server） | `SyncService.swift:636` / `schema.js:72,222` / `api.js` / `SyncService.swift:17,608` |
| 服务端 schema v5 + 迁移 | ✅ 属实 | `schema.js:3,258` |
| 拉取改冲突感知合并 | ✅ 属实 | `SyncService.swift:424-474` |
| 冲突提示 UI 存在 | ✅ 设置→数据→同步冲突，计数徽标+批量/逐条处理+字段 diff | `ContentView.swift:1285-1293, 1445-1587` |
| TaskDomainValidator 四不变量 | ⚠️ 部分：第 4 条（分支归属）**无调用方**，仅服务端兜底 | `TaskDataStore.swift:27-52` |
| saveAndVerify 写后读回 | ✅ 属实，但仅同步路径接入；UI 路径 13 处 `try? save()` 残留 | `TaskDataStore.swift:58-76` |
| 备份快照 v4 | ✅ 属实 | `StorageMigrationSafety.swift:10` |
| node --check 服务端 | ✅ 通过 | — |
| iOS 编译 | ❌→✅ 交付时 2 处错误，已修复 | 见下 |

## 验收中修复的问题

1. `PendingDeleteQueue.swift` `toTaskItem()` 缺少必填 `module:` 实参 → 编译失败。已按参数位置补传 `module: ""`（后续 shim 删除时已随 init 参数一并移除）。
2. `ContentView.swift:352` `MainActor.run`（rethrows）闭包内含 `try` 但外层未标 `try` → 编译失败。已改为 `try await MainActor.run`，错误传播到既有 do/catch。

修复后全量构建 BUILD SUCCEEDED（仅 4 条存量 Swift 6 actor-isolation 警告）。

## 遗留问题（按严重度）

1. **【高】mac 端协议哑端**：mac `ServerTaskDTO` 无 `cycle_id`（`native-mac/Seqra/Data/DatabaseModels.swift:232-254`），mac 本地 `PlannerTask.cycleID` 永不上行；mac 推送 `syncProtocolVersion=2`。数据不会被破坏（服务端 update 保留原值），但"mac 为唯一数据源"与 cycle 协议不对齐，需要 mac 端补 `cycle_id` 并升 v3。
2. **【中】iOS 侧分支归属校验空转**：`TaskDomainValidator.validate(_:spaces:branches:)` 需接入拉取与保存路径。
3. **【中】13 处 `try? save()` 吞错残留**（ContentView 12 处 + SeedData 1 处），应随页面改造接入 `saveAndVerify` 或显式 do/catch。
4. **【低】** `tasksHaveSameSyncContent` 不比较 cycleID，cycle 归属差异不触发冲突标记。
5. **【低】** 拉取侧"墓碑复活"规则（本地 pendingDelete 被远端存活任务覆盖）无 UI 提示，属有意设计。
6. **【提示】** mac 端 `fetchModules()` 已无调用方，建议 mac 端另行清理；服务端 `modules` 表/种子数据保留未删。

## 接手进度

- ✅ 第一步（2026-07-18）：module shim 全量删除 + 全工程术语统一（项目/模块→空间/分支）+ 新增 `TaskSpaceContextResolver` 统一归属解析 + 服务端 `/api/v1/modules` 三条路由与 tasks 响应 modules 数组删除（确认 mac/Android/Windows 均无依赖）。grep 验证扁平 module 零残留，BUILD SUCCEEDED。

## iOS 2.0 完整版交付（2026-07-19，Kimi 自主执行）

按 `docs/ios-2.0-ui-spec.md`（mac 2.0 提炼的实施基线）分 9 个阶段完成 UI 复刻与数据层收尾，终态 **BUILD SUCCEEDED，0 error / 0 Swift warning**：

1. **P0-1 主题**：SeqraIOSTheme 重写为 mac 三元派生模型（accent/background/foreground 三 hex 派生全色板，6 预设，序格紫默认；语义四色 #34C08B/#F5A623/#F2635B/#4C8DFF；字体/圆角/间距刻度）；玻璃拟态与渐变卡片全部替换为 1px cardBorder 描边卡；`IOSThemeManager` 已预留主题切换接口。
2. **P0-2 今日页**：hero 大卡（左 checkbox 22+标题+Space chip+备注 / 右 150 宽元信息列）、农历副文本、今日任务排除重点、取消上限 3、本周推进 4 统计卡（2×2）、空态。
3. **P0-3 任务页+回收站**：状态分组（规划中→推进中→待开始→已完成折叠）；回收站补彻底删除/清空/15 天自动清理（墓碑路径 + PurgedTrashStore 防复活）。
4. **P1-1 数据页**：SummaryScreen 死代码删除，重写为 DataScreen（4 统计卡/状态分布堆叠条/空间进度/周期汇报复制+toast）；新建 `CycleDerivation.swift` 纯函数周期派生（与 mac 同语义）。
5. **P1-2 周期页**：CycleScreen 甘特（周=7 日列/月=4–6 周格/季=13 周格，任务列固定+时间轴横滚；bar 状态四色；今日列高亮）；BoardScreen 删除。
6. **P1-3 Tab 重排**：今日(sun.max)/周期(calendar)/任务(checklist)/空间(square.grid.2x2)/我的(person.circle)；新建 MineScreen 聚合数据/回收站/设置入口 + 同步状态摘要卡。
7. **P1-4 详情+表单**：TaskDetailView 按 mac Context Panel 重排（⚡今日重点开关/元信息卡/子任务卡内联添加/底部双按钮）；TaskEditorView 表单语言对齐（34 高字段 chrome、行内新建空间、截止+3 天默认、日期钳制）。
8. **P2-1 空间页**：总览 2 列网格 + 详情画布（根卡+纵向堆叠分支列窄屏适配/虚框添加任务与分支/未分配分支列）+ 列表视图 + 重命名/删除空间分支（确认 alert + 任务去向说明）。
9. **P2-2 数据层收尾**：14 处 `try? save()` 全清（统一 `TaskDataStore.saveAndVerify` 或显式 do/catch + syncMessage 暴露）；`TaskDomainValidator.validate(_:spaces:branches:)` 接入拉取合并路径（先合空间/分支再校验任务）；`tasksHaveSameSyncContent` 补 cycleID 比较；4 条 Swift 6 actor 警告修复（nonisolated Codable + 显式闭包）。

### 终态遗留（不阻断）
- mac 端 `ServerTaskDTO` 无 `cycle_id`、协议 v2——需 mac 端补齐（服务端/mac 侧工作）。
- iOS `SpaceItem` 无 color 字段，空间色暂用循环色兜底；mac 的 Space 8 色选择器待数据层加字段后跟进。
- 冲突 UI 保存失败不回滚内存态（与原行为一致，如需严格回滚另评估 context rollback）。
- 真机/模拟器推拉验证清单见 `ios-2.0-foundation-handoff.md` 验收标准节，需在有 Simulator runtime 的环境执行。
