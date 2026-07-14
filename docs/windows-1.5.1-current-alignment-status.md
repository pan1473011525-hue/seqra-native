# Windows 1.5.1-dev 当前 Mac 对齐状态报告

审计日期：2026-07-10

## 0. 范围与判定原则

- 基线：`main` / `5f257cf6 fix(windows): polish final ui regressions`。
- 标准：Mac 实现是产品语义标准；iOS 作为已匹配的移动端参考；Windows 不是独立产品线。
- 本轮只读取当前代码与既有审计文档，不修改业务代码、不打包、不提交。
- 判定问题先回答：**Mac 是否有该行为？** Mac 没有的 Windows 行为不得作为后续功能扩张依据。

## 1. 结论摘要

- 当前 Windows 已从“补功能”进入“对齐收尾”。不建议继续叠加独立功能或重新设计主界面。
- 未发现新的 P0（功能语义错误、跨端工作数据互通失败或数据丢失）问题。
- Canvas 已正确回到本地创作画布边界：每个任务独立的文字/图片内容，既不进入 Server/LAN，也不进入 legacy JSON。
- 下一步应先验证并修正 P1 的工作数据边缘：模块 metadata 的 Windows 出站同步，以及 Daily Board 排序的跨设备一致性。它们都与 Canvas 无关。
- P2 只在 P1 稳定后处理，主要是 Mac/Windows 视觉与高级交互细节，不能借此改变已确认的信息架构。

## 2. 功能完成状态

| 模块 | Mac 状态 | Windows 当前状态 | 是否一致 | 剩余差异 |
|---|---|---|---|---|
| Shell | 桌面排期工作台、侧栏、周期工具栏 | 8 分区侧栏、动态标题、周日期条、固定右侧工具区 | 基本一致 | 设置为 Modal/Sheet，不是 Mac 独立窗口（P2） |
| Task CRUD | 新增、编辑、软删除、恢复、排序 | 已实现，日期/模块默认值及软删除已对齐 | 基本一致 | 无已确认语义偏差 |
| Task Card | 色条、2x2 meta、便签、hover 编辑/删除、双击空白进 Canvas | 已实现；卡片不再显示同步/完成圆形标记 | 基本一致 | 仅需实机继续检查间距（P2） |
| Module | 名称列表、排序、重命名、删除、metadata | 本地 CRUD、右键 popover、计数、metadata 读取已实现 | 部分一致 | Windows 未见对 Server modules API 的新增/更新/删除写入（P1） |
| Quick View | 当前周期、未完成、已完成、回收站 | 主界面按已确认规则保留前三项，回收站在个人数据 | 已确认差异 | 不回退到旧入口结构 |
| Daily Board | 默认空白、手动 placement、未完成任务候选、排序/移除 | SQLite placement、手动添加、移除不删原任务、本地排序已实现 | 基本一致 | 排序尚未见 Windows LAN 出站调用（P1） |
| Summary | 周/月/季度/年度统计、复制文本/表格 | 周/月/季度/全览、复制文本/表格 | 基本一致 | Mac 年度模式与 Windows 全览不是完全同一 period（P2） |
| Canvas | 任务独立文字/图片创作画布 | text/image 本地画布、图片本地素材、样式、层级、拖拽/缩放/删除 | 基本一致 | 缺 Mac 的缩放平移、多选、复制粘贴、分组与旋转 UI（P2，本地能力） |
| Backup | SQLite 整库备份、恢复前保护 | 整库备份、恢复前保护、恢复后 extended table 校验 | 基本一致 | Canvas 图片是本地路径引用，备份时仍需保留素材目录（已说明，P2） |
| Settings | 通用/任务/数据/备份/同步/关于 | 六分类、主题、导入导出、备份恢复、LAN 状态已落位 | 基本一致 | 窗口形态不同（P2） |
| LAN Sync | Server 中转工作数据，含 Task/Module/Daily | Task pull/push、Daily add/remove/pull、模块 metadata pull、冲突 UI 已实现 | 部分一致 | 模块出站与 Daily 排序出站待补（P1）；Canvas 不同步是正确边界 |
| Import Export | legacy `tasks + modules` 轻量迁移 | 同为 legacy `tasks + modules`，设置页已说明边界 | 一致 | 不应把 daily/canvas/sync state 塞入 legacy JSON |
| Dark Mode | 浅色/深色系统适配 | `system/light/dark` + localStorage 持久化 | 基本一致 | 仅持续实机检查视觉 token（P2） |

## 3. 数据一致性

### 3.1 Task

| 字段 | Mac / Server 语义 | Windows 当前 | 状态 |
|---|---|---|---|
| `id` | UUID 字符串 | `PlannerTask.id` / SQLite `tasks.id` | 一致 |
| `title` | 任务标题 | `title` | 一致 |
| `module` | 模块名称字符串，不是 module 外键 | `module` | 一致 |
| `owner` | 负责人，协议映射 `owner_name` | `owner` / `owner_name` | 一致 |
| `status` | `待开始/规划中/推进中/已完成` | 同一 union | 一致 |
| `color` | `note_color` / NoteColor raw value | `noteColor` / `note_color` | 一致 |
| `note` | SQLite/API `description` | `note` 映射 `description` | 一致 |
| `createdAt` | 创建时间 | TS/Rust/SQLite 读写透传 | 一致 |
| `updatedAt` | 最后修改时间 | TS/Rust/SQLite 读写透传 | 一致 |
| `version` | Server 乐观并发版本 | accepted result 回写；冲突可见 | 一致 |
| `syncStatus` | pending/syncing/synced/failed/conflict 生命周期 | Windows 包含本地状态并持久化 | 一致 |
| `deletedAt` | soft-delete tombstone | `deleted_at` / `deletedAt` | 一致 |

结论：Task 是当前最稳固的跨设备工作数据。Windows push 仅发送 `syncing` 的待提交任务，accepted result 会回写服务器的版本与 metadata；pull 合并不会静默覆盖本地 pending 任务。

### 3.2 Module

Windows 的 `modules` 表拥有 `id/name/sort_order/created_at/updated_at/deleted_at`，且 pull 会解析 Server `modules` 到 `PlannerModule`。侧栏数量是未删除 Task 的 UI 计算，不写入同步协议。

风险是方向不对称：当前 `lanSyncService.pushPlannerData()` 的请求体只含 `tasks`，而 Server 已提供 modules 的独立写 API。Windows 新建、重命名、删除、排序模块后，模块 metadata 不会以其自身记录传播到 Server；任务携带的模块名称仍可能让其他端看到名称，但 module `id/sortOrder/deletedAt` 不完整。这是 P1，不是 Task P0。

### 3.3 Daily Board

`daily_task_placements` 在 Windows 与 Mac 的语义一致：它引用 `task_id`，不复制任务；包含 `id/task_id/date/sort_order/created_at/updated_at/deleted_at`；移除为 placement soft-delete。

- Windows pull 会落库 Server 返回的 placements。
- Windows 添加和移除 placement 会调用 Server API。
- 本地 `reorder_daily_placements` 会保存 `sort_order`。
- 当前 LAN service 未见 Daily placement 排序请求，因此本地排序尚不保证传播到其他客户端（P1）。

### 3.4 Canvas

`task_canvas_items` 当前字段与 Mac 对齐：`task_id/item_type/text_content/image_path/x/y/width/height/z_index/rotation/text_font_size/text_color/text_bold/text_italic/text_alignment/group_id/created_at/updated_at/deleted_at`。

Canvas 只保存在 Windows SQLite 与本机 `canvas-assets/`：

- 不在 `lanSyncService` 的 pull/push payload 中。
- 不在 legacy JSON 的 `tasks + modules` 中。
- 不参与 Server 冲突解决。

这是明确、正确的数据边界，**不能被标为待同步差异**。

## 4. 剩余差异与风险

### P0：必须先修复

当前未发现已确认 P0。

复核结论：旧版“任务卡片画布”已迁移为 `task_canvas_items_legacy_task_cards` 留档，当前 UI 只读取 text/image Canvas item；Canvas 不进 LAN/JSON 是正确产品规则，不构成数据遗漏。

### P1：工作数据与交互一致性

1. **模块 metadata 出站同步缺口**
   - 证据：Windows LAN push body 只发送 `tasks`；Windows 未调用 Server 的 `POST/PUT/DELETE /api/v1/modules`。
   - 影响：Windows 创建、重命名、删除或重排模块后，其他端可能缺少相同的 module id、排序、删除状态。
   - 修复原则：只对齐现有 Server module API；不得扩展 Server API，不得把 modules 伪装成 task 字段。

2. **Daily placement 排序不跨设备传播**
   - 证据：Windows repository 有本地 reorder；LAN service 有 add/remove/pull，但未见调用服务端的排序 endpoint。
   - 影响：同一天的任务顺序可能在不同设备不一致，placement 本身不会丢失。
   - 修复原则：仅接入既有 Server Daily 排序 API，并保持 `daily_task_placements` 语义；不得复制任务或添加新同步对象。

3. **Canvas 高级本地交互尚未追平 Mac**
   - 影响：不影响数据协议或跨端工作数据，但影响同一设备的创作效率。
   - 缺口：画布缩放/平移、适配视图、多选、复制粘贴、分组/取消分组、旋转编辑 UI。
   - 修复原则：仅本地 Canvas UI；禁止任何 Server/LAN/JSON 入口。

### P2：视觉和平台形态

- Settings 是 Sheet/Modal，Mac 为独立 Settings Window。
- Summary 的 Windows “全览”不等于 Mac 的“年度”范围。
- Windows 周日期条、子页面返回、任务卡片和 Canvas 仍需随 1.5.1-dev RC 做实机尺寸、缩放与暗色回归，但不得改变已确认布局。
- 模块删除目前固定将任务转为“其他”；Mac 可要求用户选择替换模块。这是交互选择差异，数据不会丢失。

## 5. 同步边界复核

```text
Mac / iOS / Windows
        │
        ▼
      Server
        │
        ├── Task + sync metadata
        ├── Module metadata
        └── Daily task placements

Windows local only
        ├── Task Canvas items
        ├── canvas-assets
        ├── theme / window state / preferences
        └── SQLite backup for the same device
```

禁止把 `task_canvas_items`、Canvas 图片路径或素材内容加入 LAN、Server payload 或 legacy JSON。

## 6. 建议的后续顺序

1. **先做 P1 工作数据闭环**：审阅 Mac 对 modules 的真实调用顺序，再用现有 Server API 补 Windows module 出站；接入既有 Daily 排序 API。两项应拆开 commit 与实机跨端验证。
2. **做 1.5.1-dev Release Candidate 回归**：安装/卸载、旧库迁移、离线编辑/恢复同步、Task/Daily/Module 跨端验证；不扩功能。
3. **再做 P2 本地体验**：只在 Mac 有对应行为时，完善 Canvas 本地高级交互与少量视觉 token；Canvas 仍不进入同步。
4. **JSON v2 仅按需单独设计**：如需完整迁移，必须版本化；不可污染 legacy JSON。

## 7. 本轮产出与暂停点

- 本轮新增本文档，不改代码、不做 schema migration、不打包、不提交。
- 代码修改前应先确认目标行为已存在于 Mac 和 Server；若 Mac 没有该行为，Windows 不新增。
- 下一步暂停等待产品确认：优先处理 P1 module metadata 出站同步，还是先完成 1.5.1-dev RC 实机回归。
