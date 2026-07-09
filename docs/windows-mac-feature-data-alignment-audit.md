# Windows 对齐 Mac/iOS 功能与数据结构审计报告

## 0. 审计结论摘要

- Windows 不建议继续叠加新功能，建议先回正 Mac/iOS 标准偏差。
- 最大 P0 风险是 Canvas / 任务画布：Mac 是每个任务独立的图片 + 文字随想速记/创意画布，Windows 当前仍是把其他任务卡片放入画布，功能语义和 schema 均不一致。
- 第二类 P0/P1 风险集中在跨端数据：Windows TS/Rust 对外模型丢失 `createdAt/updatedAt/version/syncStatus/lastModifiedBy`，LAN sync push 只同步 tasks，pull 忽略 server 已返回的 `daily_task_placements`，Canvas 当前没有 Mac 等价 payload。
- JSON 导入导出在 Mac 与 Windows 当前均是 legacy `tasks + modules`，因此作为“旧 JSON 迁移”一致；但它不是完整业务备份，不能承诺包含 daily placements / Canvas。
- SQLite 备份恢复方向基本一致，因备份整库，天然覆盖 daily placements 和 Canvas 表；但 Mac/Windows 恢复校验必需表都未显式要求 `daily_task_placements` / `task_canvas_items`。
- 下一轮优先修复方向：先重做 Windows Canvas schema + UI + repository/command，再补 LAN daily placements 落库与 TS/Rust 字段透传。

## 1. 当前 Git 状态

- 分支：`main`
- HEAD：`227d29b8 fix(windows): align canvas entry and shell regressions`
- 审计开始前工作区：仅 `?? reasonix.toml`
- 本轮只新增本文档，不改业务代码，不提交，不 push，不打包。

## 2. Mac/iOS 标准总览

| 模块 | Mac/iOS 标准 | Windows 当前状态 | 是否一致 | 风险等级 | Windows 修复方向 |
|---|---|---|---|---|---|
| 主界面 Shell | Mac sidebar + toolbar + 快速查看；iOS不提供桌面 shell | 已按多轮实机回归修复接近 Mac | 基本一致 | P2 | 保持已确认结构，后续只微调 |
| 任务卡片 | 2x2 meta、便签、hover 编辑/删除、双击非控件区进 Canvas | 基本一致，双击防误触已加 | 基本一致 | P2 | Canvas 重做后保留入口逻辑 |
| 任务 CRUD | module 为名称字符串，中文状态/优先级，yyyy-MM-dd 日期，软删除 | UI一致，但 TS/Rust DTO 丢部分元数据 | 部分一致 | P1 | 对外模型补齐元数据字段 |
| 模块系统 | modules 表 + task.module 字符串；删除模块需替换或移至其他 | 基本一致，右键 popover 已对齐 | 基本一致 | P2 | 保持数量统计排除软删除 |
| 今日任务 | 默认空白，手动从未完成任务添加，SQLite `daily_task_placements` | 已实现 SQLite placements | 基本一致 | P1 | LAN pull/push 对齐 daily placement |
| 任务总结 | 周/月/季度/年度，复制文本和表格 | Windows 周/月/季度/全览，复制文本/表格已对齐主要格式 | 小差异 | P2 | 是否需要年度模式需人工确认 |
| Canvas | 任务独立文字/图片画布，拖动/缩放/旋转/复制/分组/样式 | 任务独立，但 item 是任务卡片引用 | 不一致 | P0 | 按 Mac 重做 |
| JSON 导入导出 | Legacy JSON 仅 tasks/modules | Windows 也仅 tasks/modules | 作为 legacy 一致 | P1 | 文档明确不含 daily/canvas；后续如做完整迁移需新格式 |
| SQLite 备份恢复 | 整库备份/恢复，恢复前保护备份 | Windows 已有整库备份/恢复 | 基本一致 | P1 | 校验表建议追加 daily/canvas |
| LAN 同步 | server tasks-first，iOS已解析 modules/daily placements 并支持 daily mutation | Windows tasks push；pull modules；忽略 daily placements | 不完整 | P0/P1 | 补 daily placement payload；Canvas 需等服务端协议 |
| 设置页 | Mac 独立 Settings，含外观/任务/数据/备份/同步/关于 | Windows modal/sheet，功能基本落位 | 可接受差异 | P2 | 桌面独立窗口可后续评估 |
| 回收站 | 快速查看含 trash，主界面保留软删除/恢复/永久删除 | Windows 入口在个人数据，功能可用 | 入口差异已用户确认 | P2 | 不回退 |

## 3. 主界面 Shell

### 3.1 Mac/iOS 标准

- Mac `ContentView.swift` 左侧栏包含品牌、周期视图、日历周期、快速查看、工作辅助、搜索、模块、个人数据等区域。
- Mac `PlannerQuickView` 包含 `当前周期 / 未完成 / 已完成 / 回收站`；当前 Windows 已按用户实机规则将主界面快速查看收敛为 `当前周期 / 未完成 / 已完成`，回收站置于底部个人数据。
- Mac 工作辅助入口为今日任务和任务总结，点击进入对应工作区。
- Mac 标题从 `viewMode + quickView` 或当前 workspace 派生，周日期条仅周视图当前周期显示。
- iOS 不是桌面 shell 标准，但 Today/Summary 入口与语义已匹配。

### 3.2 Windows 当前实现

- `windows-tauri/src/App.tsx` 已有 8 分区侧栏、快速查看 3 入口、个人数据 `回收站 / 设置`、工作辅助 `今日任务 / 任务总结`。
- 顶部标题 `workspaceTitle` 按 `planner/daily/summary/canvas` 与 `viewMode/quickView` 派生。
- `showWeekStrip = workspaceMode === "planner" && viewMode === "周" && quickView === "当前周期"`。
- 暗色模式通过 `ThemeMode` + `localStorage` + body class 实现。

### 3.3 差异

- Mac 快速查看模型仍包含 trash，但 Windows 主界面已按实机确认把 trash 移至个人数据。这是产品确认差异，不建议回退。
- Windows 设置页是 Modal/Sheet，不是 Mac 独立 Settings Window。当前可接受，后续如追求桌面一致性可评估独立 Tauri 窗口。
- 旧 `docs/windows-tauri-development-spec.md` 部分“未实现”标记滞后，需要后续同步更新，但本报告不修改该文档。

### 3.4 数据结构影响

- Shell 本身不新增数据结构。
- 暗色模式只用 `localStorage seqra.themeMode`，不进入 SQLite。

### 3.5 Windows 修复要求

- 保持已实机确认的快速查看 3 入口、个人数据 `回收站 / 设置`、模块右键 popover、卡片 hover 编辑/删除。
- 后续修复 Canvas 时，不要恢复左侧“任务画布”入口。

## 4. 任务卡片

### 4.1 Mac/iOS 标准

- Mac `TaskCardView.swift` 固定结构：优先级色条、标题/日期、2x2 meta grid、便签、hover/上下文编辑删除。
- 双击任务卡片非控件区域进入该任务的 `TaskCanvasView`；控件区、按钮、输入、选择器、便签编辑不应误触。
- iOS 卡片交互以触摸列表为主，不作为桌面双击标准。

### 4.2 Windows 当前实现

- `TaskCard.tsx` 已实现默认/速览两种密度、2x2 meta、便签、hover 编辑/删除。
- `handleCanvasDoubleClick` 排除 `button/input/textarea/select/a/label/h2/time/.task-tags/.card-meta-grid/.card-note/.action-rail/.task-title-row`。
- 双击进入的是 `onOpenCanvas(task)`，入口方向已对齐。

### 4.3 差异

- 入口行为基本一致；真正偏差在 Canvas 目标页内容模型，不在卡片入口。

### 4.4 数据结构影响

- 卡片字段依赖 `PlannerTask`。Windows TS/Rust 对外模型缺少 Mac/iOS 的元数据字段，见 17.1。

### 4.5 Windows 修复要求

- 重做 Canvas 时保留现有双击入口和误触排除。
- 若补齐 task 元数据，卡片 UI 不必暴露所有字段，但 repository/Rust/Sync 需要透传。

## 5. 任务 CRUD

### 5.1 Mac/iOS 标准

- Mac `PlannerTask`：`id,title,module,owner,start,end,createdAt,order,priority,status,noteColor,note,deletedAt,updatedAt,version,syncStatus,lastModifiedBy`。
- Mac SQLite `tasks`：`description` 存便签，`module` 是名称字符串，`status/priority/note_color` 存中文或 color raw value，日期为 `yyyy-MM-dd`，软删除用 `deleted_at`。
- iOS `TaskItem` 与 Mac 的任务语义一致，包含 `createdAt/updatedAt/deletedAt/sortOrder/version/syncStatusRaw/lastModifiedBy`。

### 5.2 Windows 当前实现

- Windows SQLite `tasks` schema 接近 Mac：有 `created_at/updated_at/version/last_modified_by/sync_status/sort_order`。
- 但 `windows-tauri/src/types.ts` 与 `lib.rs::PlannerTask` 暴露给前端/JSON 的模型只包含 `id,title,module,owner,start,end,order,priority,status,noteColor,note,deletedAt`。
- `save_planner_data` 会整体保存 tasks/modules，未从前端携带 `version/syncStatus/lastModifiedBy`。

### 5.3 差异

- P1：SQLite 内有元数据，但 TS/Rust DTO 截断，导致 JSON、LAN push、UI 保存可能重置或丢失同步元信息。
- Mac `PlannerStore.save()` 也走 legacy import，会重建 tasks；但 Mac 同步链路仍依赖 SQLite 字段和 server DTO。Windows 不能继续忽略这些字段。

### 5.4 数据结构影响

- 需要补 TS `PlannerTask` 可选字段，Rust `PlannerTask` serde 字段，TaskRow 映射。
- 不一定立即改 UI，但必须避免数据往返丢字段。

### 5.5 Windows 修复要求

- 补齐 `createdAt/updatedAt/version/syncStatus/lastModifiedBy` 的读写透传。
- 保存时 preserve existing metadata，新增任务再初始化默认元数据。

## 6. 模块系统

### 6.1 Mac/iOS 标准

- Mac `modules` 表字段：`id,name,sort_order,created_at,updated_at,deleted_at`。
- 任务通过 `module` 名称字符串关联，不是 module_id。
- Mac 新增/编辑任务会确保模块存在；重命名模块会级联任务里的 module 名称；删除模块预设可要求替换。
- iOS 通过 `SharedModuleStore` 消费服务端 modules。

### 6.2 Windows 当前实现

- Windows SQLite `modules` 字段与 Mac 接近。
- UI 模块列表和任务下拉已同源，模块计数使用未删除任务。
- 删除模块时任务移至“其他”。

### 6.3 差异

- Mac 删除模块在被任务使用时有替换确认；Windows 固定迁移到“其他”。这是 P2/P1 交互差异，数据不丢但选择少。
- Windows `PlannerData.modules` 是字符串数组，不含 module id/sort_order/updated_at/deleted_at，LAN pull 可解析 server modules 但本地保存只保留 name 列表。

### 6.4 数据结构影响

- 若要完整同步 modules，需要 Windows TS 增加 Module DTO 或 repository 层保留 metadata；当前业务 UI 可继续用字符串列表。

### 6.5 Windows 修复要求

- 短期保持字符串模块即可；LAN/JSON 若宣称完整跨端，需要新增 module metadata payload。

## 7. 今日任务 / 每日看板

### 7.1 Mac/iOS 标准

- Mac `DailyBoardView` 默认按日期空白，用户点击“添加任务”从现有未完成任务选择。
- `AddToDailyBoardSheet` 候选来源：`deletedAt == nil && status != .done`。
- 从今日移除只 soft-delete placement，不删除原任务。
- 支持拖拽排序，保存到 `daily_task_placements.sort_order`。
- iOS `DailyTaskPlacement` 明确 mirrors Mac `daily_task_placements` schema；iOS 通过 server 响应解析 `daily_task_placements` 并缓存。

### 7.2 Windows 当前实现

- `DailyBoard.tsx` 默认手动添加，候选来源为所有未删除且状态不是已完成。
- Windows SQLite 有 `daily_task_placements`，commands：`load/add/remove/reorder_daily_placements`。
- 新增今日任务后自动加入当天 placement。

### 7.3 差异

- P1：Windows 本地 daily board 已基本对齐。
- P0/P1：Windows LAN pull 忽略服务端 `/api/v1/tasks?includeDeleted=1` 返回的 `daily_task_placements`；push 不发送 daily placement mutation。iOS 已支持 add/remove/reorder mutations。

### 7.4 数据结构影响

必须保留字段：

- 表名：`daily_task_placements`
- `id TEXT PRIMARY KEY`
- `task_id TEXT NOT NULL`
- `date TEXT NOT NULL`
- `sort_order INTEGER NOT NULL DEFAULT 0`
- `created_at TEXT NOT NULL`
- `updated_at TEXT NOT NULL`
- `deleted_at TEXT`
- Mac 约束：`UNIQUE(date, task_id)`
- Windows 约束：partial unique index `WHERE deleted_at IS NULL`
- 索引：按 date/deleted_at、task_id 检索。

### 7.5 Windows 修复要求

- LAN pull 后把 `daily_task_placements` 写入 Windows SQLite。
- 补 daily placement push/mutation/reorder，或在 UI 明确“同步不含今日任务”。
- JSON legacy 不包含 placement，应在导入导出 UI 文案说明。

## 8. 任务总结

### 8.1 Mac/iOS 标准

- Mac `SummaryView` 支持周/月/季度/年度，统计总计、已完成、推进中、规划中、待开始、其他、完成率。
- Mac 复制汇报文本格式包含标题、总计、各状态数量、完成率、按状态分组任务、便签。
- Mac 复制表格为 tab-separated：`任务名称 模块 负责人 状态 开始日期 截止日期 便签`。
- iOS 有 `SummaryScreen`，作为移动端匹配参考。

### 8.2 Windows 当前实现

- `SummaryBoard.tsx` 支持复制总结和复制表格，主要格式已对齐 Mac。
- Windows 周/月/季度/全览，没有 Mac Summary 的“年度”模式。

### 8.3 差异

- P2：Windows 的全览对应主 shell viewMode，不等同 Mac Summary 的年度。
- P2：Windows 统计面板未显示“其他”状态；当前状态枚举固定中文四项，实际影响低。

### 8.4 数据结构影响

- 无新增表；依赖 tasks。

### 8.5 Windows 修复要求

- 如果要求 Summary 与 Mac 完全一致，增加年度 period；否则记录为平台确认差异。

## 9. Canvas / 任务画布

必须特别详细。

### 9.1 Mac/iOS 标准

- Mac Canvas 是每个任务独立的“随想速记 / 创意画布”，不是任务卡片看板。
- iOS 目录未找到 Canvas 实现；Canvas 标准以 Mac 为准，iOS 不作为 Canvas 验证参考。

### 9.2 Mac Canvas 入口

- Mac `ContentView` 持有 `canvasTask: PlannerTask?`。
- 当 `canvasTask` 存在时显示 `TaskCanvasView(task: canvasTask, repository: canvasRepository)`。
- `TaskCardView` 通过双击任务卡片被动区域调用 `onOpenCanvas(task)`。
- 入口是任务专属 Canvas；不是左侧工作辅助里的独立入口。

### 9.3 Mac Canvas 支持的元素

- 支持元素类型：`text`、`image`。
- 支持添加文字、添加图片。
- 支持拖动、缩放画布、回到中心、适配视图。
- 支持元素拖动、尺寸调整、旋转。
- 支持删除、复制/粘贴、右键菜单。
- 支持多选、成组/取消成组。
- 支持文字样式：字号、颜色、粗体、斜体、对齐。
- 未找到 Mac Canvas 支持“任务卡片”元素；因此任务卡片元素不是标准。

### 9.4 Mac Canvas 数据模型

- 表名：`task_canvas_items`
- `id TEXT PRIMARY KEY`
- `task_id TEXT NOT NULL`：所属任务 id
- `item_type TEXT NOT NULL`：`text` / `image`
- `text_content TEXT`
- `image_path TEXT`
- `x REAL NOT NULL`
- `y REAL NOT NULL`
- `width REAL NOT NULL`
- `height REAL NOT NULL`
- `z_index INTEGER NOT NULL DEFAULT 0`
- `rotation REAL NOT NULL DEFAULT 0`
- `text_font_size REAL NOT NULL DEFAULT 17`
- `text_color TEXT NOT NULL DEFAULT '#1F1F1F'`
- `text_bold INTEGER NOT NULL DEFAULT 0`
- `text_italic INTEGER NOT NULL DEFAULT 0`
- `text_alignment TEXT NOT NULL DEFAULT 'left'`
- `group_id TEXT`
- `created_at TEXT NOT NULL`
- `updated_at TEXT NOT NULL`
- `deleted_at TEXT`
- 索引：`idx_task_canvas_items_task ON task_canvas_items(task_id, deleted_at, z_index)`

### 9.5 图片 / 文字存储方式

- 图片通过 `CanvasAssetService.copyImage(from:)` 复制到 App Support 下 `canvas-assets/`，SQLite 保存 copied image absolute path。
- 文字保存在 `text_content`，样式保存在 text fields。
- 位置、尺寸、层级、旋转直接保存在 SQLite item 行。
- Canvas 随 SQLite 整库备份进入备份；legacy JSON 导出未包含 Canvas。
- 当前 server/LAN sync 未找到 Canvas endpoint 或 payload；需要人工确认未来协议。

### 9.6 Windows 当前实现

- `TaskCanvas.tsx` 的 props 是 `tasks/items/ownerTask`，按钮文案是“添加任务”。
- `CanvasItem` 字段是 `ownerTaskId + taskId + x/y/width/height/rotation/zIndex`，其中 `taskId` 指向被放入画布的任务卡片。
- Windows `task_canvas_items` schema 有 `owner_task_id` 和 `task_id`，没有 `item_type/text_content/image_path/text_* / group_id`。
- UI 渲染的是 `.canvas-task-card`，展示任务标题、模块、负责人、状态、日期、便签。

### 9.7 差异与风险

- P0：功能方向错误。Mac Canvas 是图片/文字创意画布；Windows 是任务卡片布局板。
- P0：数据结构无法表达 Mac Canvas 数据。Windows schema 无法存 text/image、图片路径、文字样式、group。
- P0：跨端迁移会丢数据。Mac Canvas 行无法导入 Windows 当前 schema；Windows Canvas 行对 Mac 没有语义。
- P1：上一轮加的 `owner_task_id` 只修正“每任务独立”，没有修正 item 类型。

### 9.8 Windows 是否需要重做

结论：需要按 Mac 重做，不是轻微修正。

### 9.9 Windows 重做建议

- schema：迁移 `task_canvas_items` 到 Mac 等价字段。可保留旧表备份或迁移旧 task-card item 为废弃数据，不应继续作为主 UI。
- Rust：替换 `CanvasItemRow`，新增 commands：
  - `load_task_canvas_items(task_id)`
  - `add_task_canvas_text_item(task_id)`
  - `add_task_canvas_image_item(task_id, source_path 或通过 dialog)`
  - `update_task_canvas_item(item)`
  - `delete_task_canvas_item(id)`
  - 批量更新用于拖动/分组。
- TS：`CanvasItem` 增加 `itemType,textContent,imagePath,textFontSize,textColor,textBold,textItalic,textAlignment,groupId`，去掉 task-card 引用语义。
- UI：重写 `TaskCanvas.tsx` 为文字/图片画布；保留从任务卡双击进入。
- 文件：新增/复用 Tauri dialog 选择图片；图片 copy 到 app data `canvas-assets`，SQLite 只存路径。
- JSON/LAN：先不宣称支持 Canvas 同步；等 server payload 设计后再接。

## 10. JSON 导入导出

### 10.1 Mac 标准

- `SQLitePlannerRepository.exportLegacyJSON()` 返回 `PlannerData(tasks, modules)`。
- `importLegacyJSON` 删除并重建 `tasks/modules`。
- legacy JSON 不包含 `daily_task_placements`、Canvas、sync_state、server_meta、sync_events、devices。

### 10.2 Windows 当前实现

- `export_planner_json` / `import_planner_json` 也是 `PlannerData { tasks, modules }`。
- 文件导入导出复用该 JSON。

### 10.3 差异

- 作为 legacy JSON：基本一致。
- 作为“完整迁移/跨端备份”：P1 风险，daily placements 和 Canvas 会丢。
- Windows DTO 还会丢 task 元数据，风险高于 Mac legacy JSON。

### 10.4 Windows 修复要求

- 短期：UI 文案明确“JSON 仅导入/导出任务和模块，不包含今日任务、Canvas、同步状态”。
- 中期：如要完整迁移，新增版本化 JSON 格式，不要改坏 legacy 格式。

## 11. 备份 / 恢复

### 11.1 Mac/iOS 标准

- Mac SQLite 备份用整库文件，验证 SQLite open read-only、`PRAGMA integrity_check`、必需表、任务/模块计数。
- 恢复前创建保护备份，替换主库后重新打开并验证。
- iOS 不是 SQLite 备份标准。

### 11.2 Windows 当前实现

- Windows `create_manual_backup` 使用 `VACUUM INTO` 创建 `.sqlite`。
- `restore_sqlite_backup` 先校验，再创建 `seqra-before-restore-*`，替换主库并 reopen/validate。
- 校验必需表为 `users/projects/tasks/modules/sync_state`，与 Mac 一致。

### 11.3 差异

- P1：Mac/Windows 校验表都未把 `daily_task_placements` 和 `task_canvas_items` 作为 required tables；如果未来这些是核心业务表，恢复校验可能放过旧库。

### 11.4 Windows 修复要求

- Canvas 重做后，将 `daily_task_placements` 和 `task_canvas_items` 纳入 required table 校验，或至少在校验结果中提示缺失为降级。

## 12. LAN 同步

### 12.1 Mac/iOS 标准

- `docs/SYNC_DESIGN.md` 原设计是 tasks-first，本地优先，version + updated_at 冲突策略。
- Server `/api/v1/tasks?includeDeleted=1` 返回 tasks，并附带 `daily_task_placements`、`modules`。
- Server `/api/v1/sync/push` 目前处理 tasks。
- iOS `SyncService.fetchTasks()` 解析 tasks、daily placements、modules；iOS 有 daily placement add/delete/reorder mutation endpoints。

### 12.2 Windows 当前实现

- `lanSyncService.pullPlannerData()` 拉 tasks，解析 modules，但忽略 `daily_task_placements`。
- `pushPlannerData()` 只向 `/api/v1/sync/push` 发送 tasks。
- `toServerTask()` 没有发送 `version/updated_at/created_at/sync_status/last_modified_by`。

### 12.3 差异

- P0/P1：Windows 与 iOS 在 daily placement 同步上不一致。Windows 从 server 拉取后不会还原今日任务。
- P1：Windows push 没有携带 version，冲突保护弱。
- P0：Canvas 无 LAN sync 协议，且 Windows Canvas 当前模型错误，不能接协议。

### 12.4 Windows 修复要求

- 先补 `daily_task_placements` pull 落库，随后补 add/remove/reorder mutation。
- 补 task metadata DTO，push 携带 version/last_modified_by 等字段。
- Canvas sync 必须等 Mac Canvas schema 被 Windows 对齐后，再设计 server endpoint。

## 13. 设置页

### 13.1 Mac/iOS 标准

- Mac `SettingsView` 独立窗口，包含通用/任务/数据/备份/同步/关于等能力，并含 server/pairing 状态。
- iOS 有配对、服务器 URL、同步相关设置。

### 13.2 Windows 当前实现

- `SettingsPanel.tsx` 是 Modal/Sheet，包含通用、任务、数据、备份、同步、关于。
- 外观模式已可切换；数据页导入导出；备份页创建/列表/恢复；同步页有 LAN 基础配置和 pull/push。

### 13.3 差异

- P2：Windows 不是独立设置窗口。
- P1：同步设置存在但 sync payload 不完整，容易让用户误以为所有业务数据都同步。

### 13.4 Windows 修复要求

- 在补齐 sync 前，设置页同步文案应明确“当前同步范围”。
- 不要把导入/导出/备份入口放回主界面底栏。

## 14. 回收站

### 14.1 Mac/iOS 标准

- Mac 软删除用 `deletedAt`，回收站可恢复或永久删除；`cleanExpiredTrash` 15 天清理。
- 回收站任务不计入常规模块数量。

### 14.2 Windows 当前实现

- Windows `softDeleteTask` 设置 `deletedAt`，恢复置空，永久删除从数组删除并保存。
- 模块计数基于未删除任务。

### 14.3 差异

- P1/P2：未找到 Windows 15 天自动清理逻辑。
- P2：回收站入口位置已按用户确认放在个人数据，不在快速查看。

### 14.4 Windows 修复要求

- 后续确认是否补 15 天清理。
- LAN push 需要完整同步 `deleted_at` 和 version。

## 15. 搜索 / 筛选 / 排序

### 15.1 Mac/iOS 标准

- Mac 搜索范围：标题、模块、负责人、状态、便签。
- 快速查看：
  - 当前周期：按周期范围，是否显示已完成受设置影响。
  - 未完成：未删除且非已完成，并仍受当前 mode/range 影响，`mode == all` 时全量。
  - 已完成：未删除且已完成，并受 range 影响。
  - 回收站：已删除。
- 排序支持默认、开始日期、截止日期、优先级、状态、模块、负责人。

### 15.2 Windows 当前实现

- 搜索、模块筛选、排序字段已实现。
- Windows `filterQuickView` 中“未完成”是不限制是否过期的所有未完成任务，这是用户实机确认规则，与 Mac 当前代码存在差异。

### 15.3 差异

- P2/P1：未完成视图是否受周期范围限制存在 Mac/用户确认差异。当前应尊重已确认 Windows 规则，除非用户重新要求回到 Mac。
- 拖拽排序在非默认排序下已有提示，符合预期。

### 15.4 Windows 修复要求

- 不在 Canvas 修复轮里改快速查看逻辑。
- 若要绝对 Mac 对齐，需要单独确认“未完成是否按周期过滤”。

## 16. 快捷键 / 右键 / 桌面交互

### 16.1 Mac/iOS 标准

- Mac Canvas 支持 Cmd+C/Cmd+V、Delete、Cmd+G、Cmd+Shift+G、右键菜单。
- Mac 主界面模块有 popover/alert，不使用浏览器默认菜单。

### 16.2 Windows 当前实现

- App 全局 `contextmenu` preventDefault；模块行自定义右键 popover。
- Canvas 当前任务卡片版只支持拖动和移除，缺 Mac Canvas 快捷键/右键/复制/分组/样式。

### 16.3 差异

- P0/P1：Canvas 交互能力随模型错误一起缺失。
- 主界面右键菜单屏蔽已对齐 Tauri 桌面要求。

### 16.4 Windows 修复要求

- 重做 Canvas 时同步实现最小快捷键：Delete、Ctrl/Cmd+C、Ctrl/Cmd+V，右键菜单，后续再补 group。

## 17. 数据结构对齐表

### 17.1 tasks

| 字段 | Mac SQLite 字段 | Mac Swift 模型字段 | iOS 模型字段 | Windows SQLite 字段 | Windows TS 字段 | Server JSON 字段 | 是否一致 | Windows 修复建议 |
|---|---|---|---|---|---|---|---|---|
| id | id | id | id | id | id | id | ✅ | 保持 UUID string |
| title | title | title | title | title | title | title | ✅ | 保持 |
| note/description | description | note | note | description | note | description | ⚠️ | 映射需继续明确 |
| module | module | module | module | module | module | module | ✅ | name string，不引 module_id |
| owner | owner_name | owner | owner | owner_name | owner | owner_name / owner | ✅ | 保持 owner_name |
| status | status | status | statusRaw | status | status | status | ✅ | 中文 raw value |
| priority | priority | priority | priorityRaw | priority | priority | priority | ✅ | 中文 raw value |
| noteColor | note_color | noteColor | noteColorRaw | note_color | noteColor | note_color / noteColor | ✅ | `paper/sage/sky/lavender/peach/wheat` |
| start | start_date | start | startDate | start_date | start | start_date / start | ✅ | yyyy-MM-dd |
| end | due_date | end | dueDate | due_date | end | due_date / end | ✅ | yyyy-MM-dd |
| sort | sort_order | order | sortOrder | sort_order | order | sort_order / order | ✅ | 保持 double |
| created | created_at | createdAt | createdAt | created_at | ❌ | created_at | ❌ | TS/Rust DTO 补字段 |
| updated | updated_at | updatedAt | updatedAt | updated_at | ❌ | updated_at | ❌ | TS/Rust DTO 补字段 |
| deleted | deleted_at | deletedAt | deletedAt | deleted_at | deletedAt | deleted_at / deletedAt | ✅ | 保持 soft delete |
| version | version | version | version | version | ❌ | version | ❌ | TS/Rust/Sync 补字段 |
| sync status | sync_status | syncStatus | syncStatusRaw | sync_status | ❌ | sync_status | ❌ | TS/Rust/Sync 补字段 |
| last modified | last_modified_by | lastModifiedBy | lastModifiedBy | last_modified_by | ❌ | last_modified_by | ❌ | TS/Rust/Sync 补字段 |

### 17.2 modules

| 字段 | Mac SQLite | Mac Swift | iOS | Windows SQLite | Windows TS | Server JSON | 是否一致 | Windows 修复建议 |
|---|---|---|---|---|---|---|---|---|
| id | id | 未暴露给 UI | ServerModuleDTO.id | id | ❌ | id | ⚠️ | UI可用 name；同步需 DTO |
| name | name | String | name | name | modules: string[] | name | ✅ | 保持 name 唯一 |
| sort_order | sort_order | module order | sort_order | sort_order | ❌ | sort_order | ⚠️ | 同步时保留 |
| created_at | created_at | 未暴露 | 未找到 | created_at | ❌ | created_at | ⚠️ | 仅同步/备份需要 |
| updated_at | updated_at | 未暴露 | 未找到 | updated_at | ❌ | updated_at | ⚠️ | 仅同步/备份需要 |
| deleted_at | deleted_at | 软删除 | deleted_at | deleted_at | ❌ | deleted_at | ⚠️ | module 删除同步需补 |

### 17.3 daily_task_placements

| 字段/约束 | Mac | iOS | Windows | 是否一致 | Windows 修复建议 |
|---|---|---|---|---|---|
| table/model | `daily_task_placements` | `DailyTaskPlacement` JSON cache | `daily_task_placements` | ✅ | 保持 |
| id | TEXT PK | String | TEXT PK | ✅ | 保持 |
| task_id | TEXT | taskId | TEXT | ✅ | 保持 |
| date | TEXT yyyy-MM-dd | date | TEXT | ✅ | 保持 |
| sort_order | INTEGER | Int | INTEGER | ✅ | 保持 |
| created_at | TEXT | Date | TEXT | ✅ | 保持 |
| updated_at | TEXT | Date | TEXT | ✅ | 保持 |
| deleted_at | TEXT | Date? | TEXT | ✅ | 保持 |
| unique | UNIQUE(date, task_id) | Store 去重 | partial unique active | ⚠️ | 可接受，但需迁移策略明确 |
| indexes | date/deleted_at | N/A | date/task/active | ✅ | 保持 |

### 17.4 Canvas 数据

| 字段 | Mac 表/模型 | Windows 表/模型 | 是否一致 | Windows 修复建议 |
|---|---|---|---|---|
| table | `task_canvas_items` | `task_canvas_items` | 名同义不同 | 按 Mac 语义重做 |
| owner task | `task_id` | `owner_task_id` | ❌ | 移除 owner_task_id 或迁移为 task_id |
| item type | `item_type` text/image | ❌ | ❌ | 必加 |
| text | `text_content` | ❌ | ❌ | 必加 |
| image | `image_path` | ❌ | ❌ | 必加 |
| task card ref | ❌ | `task_id` 指被放入卡片任务 | ❌ | 废弃 |
| x/y/width/height | ✅ | ✅ | ✅ | 保持 |
| z/rotation | ✅ | ✅ | ✅ | 保持 |
| text style | font/color/bold/italic/alignment | ❌ | ❌ | 必加 |
| group | group_id | ❌ | ❌ | 后续补 |
| created/updated/deleted | ✅ | ✅ | ✅ | 保持 |

### 17.5 sync payload

| payload | Mac/server | iOS | Windows | 是否一致 | Windows 修复建议 |
|---|---|---|---|---|---|
| tasks pull | `/api/v1/tasks?includeDeleted=1` | 解析 | 解析 | ✅ | 保持 |
| modules pull | response.modules | 解析 SharedModuleStore | 解析为 names | ⚠️ | 保留 sort/id metadata |
| daily pull | response.daily_task_placements | 解析 DailyPlacementStore | 忽略 | ❌ | 落库 |
| tasks push | `/api/v1/sync/push` tasks | 支持 version/conflict | tasks-only, 缺 version | ⚠️ | 补 metadata |
| daily mutations | REST add/delete/reorder | 支持 pending mutations | 未实现 | ❌ | 补 |
| canvas sync | 未找到 | 未找到 | 未实现且模型错 | ❌ | 先重做本地，再设计协议 |

### 17.6 JSON payload

| payload | Mac export | Mac import | Windows export | Windows import | 是否一致 | Windows 修复建议 |
|---|---|---|---|---|---|---|
| tasks | ✅ | ✅ | ✅ | ✅ | ⚠️ | Windows 补 task metadata |
| modules | ✅ string[] | ✅ string[] | ✅ string[] | ✅ string[] | ✅ | 保持 legacy |
| daily placements | ❌ | ❌ | ❌ | ❌ | ✅ legacy一致 | UI说明不包含 |
| canvas | ❌ | ❌ | ❌ | ❌ | ✅ legacy一致 | 不作为完整备份 |
| deleted items | tasks 内 deletedAt | ✅ | tasks 内 deletedAt | ✅ | ✅ | 保持 |
| sync state | ❌ | ❌ | ❌ | ❌ | ✅ legacy一致 | 完整迁移另开格式 |

## 18. P0 / P1 / P2 风险清单

| 风险 | 等级 | 说明 | 修复方向 |
|---|---|---|---|
| Windows Canvas 是任务卡片画布，不是 Mac 图片/文字画布 | P0 | 功能方向错误，跨端数据不可互通 | 重做 schema/Rust/TS/UI |
| Windows Canvas schema 无法表达 Mac Canvas item | P0 | Mac text/image 数据导入即丢 | 按 Mac `task_canvas_items` 字段迁移 |
| Windows LAN pull 忽略 daily placements | P0/P1 | iOS/Mac 今日任务同步到 server 后 Windows 看不到 | pull 后落库 |
| Windows LAN push 不含 daily mutations | P1 | Windows 今日任务改动不同步到 iOS | 增加 add/remove/reorder mutation |
| Windows task DTO 丢 version/updatedAt/syncStatus | P1 | 冲突处理和同步元信息可能丢 | DTO/mapper 补字段 |
| JSON 被误当完整备份 | P1 | daily/canvas 不包含 | 文案说明或新版本化格式 |
| 备份恢复校验不检查 daily/canvas 表 | P1 | 旧库可能通过校验但缺核心表 | Canvas 重做后补校验 |
| Summary 年度/全览差异 | P2 | 功能可用但不完全一致 | 人工确认 |
| 未完成快速查看是否受周期限制 | P2/P1 | 当前 Windows 按用户确认不限制过期，Mac 代码受 mode/range | 不主动改，需再确认 |

## 19. Windows 修复优先级

1. P0：Canvas 按 Mac 重做。
2. P0/P1：LAN pull 落库 daily placements，push daily mutations。
3. P1：补齐 PlannerTask metadata 的 TS/Rust/Sync DTO。
4. P1：备份恢复校验补 daily/canvas 表。
5. P1：JSON 文案说明，或设计完整导入导出 v2。
6. P2：Summary 年度模式、Settings 独立窗口、模块删除替换流程等交互细节。

## 20. 下一轮 Windows 修复计划

### Step 1：Canvas schema 对齐 Mac

- 目标：让 Windows SQLite 能表达 Mac Canvas。
- 修改文件：`windows-tauri/src-tauri/src/schema.rs`、`windows-tauri/src-tauri/src/db.rs`、`windows-tauri/src-tauri/src/lib.rs`、`windows-tauri/src/types.ts`。
- 是否改 schema：是。
- 是否迁移数据：是；旧 Windows task-card canvas 不能等价迁移，建议保留旧列/旧表备份或软废弃，并明确旧数据不再展示。
- 是否影响 JSON：暂不影响 legacy JSON。
- 是否影响 LAN sync：暂不接 Canvas LAN。
- 验证方式：cargo check、typecheck、打开旧库不崩、每个任务 Canvas 独立。
- 建议 commit message：`fix(windows): align task canvas schema with mac`

### Step 2：Canvas UI 重做为文字/图片画布

- 目标：替换“添加任务”画布为“添加文字 / 添加图片”画布。
- 修改文件：`windows-tauri/src/components/TaskCanvas.tsx`、`windows-tauri/src/styles.css`、必要时 Rust 图片 copy command。
- 是否改 schema：依赖 Step 1。
- 是否迁移数据：否。
- 是否影响 JSON：否。
- 是否影响 LAN sync：否。
- 验证方式：双击任务进专属画布，添加文字/图片、拖动、删除、返回后持久化。
- 建议 commit message：`fix(windows): rebuild task canvas as creative notes board`

### Step 3：补 task metadata 透传

- 目标：Windows 不再丢 `createdAt/updatedAt/version/syncStatus/lastModifiedBy`。
- 修改文件：`windows-tauri/src/types.ts`、`windows-tauri/src-tauri/src/lib.rs`、`windows-tauri/src-tauri/src/db.rs`、`windows-tauri/src/services/lanSyncService.ts`。
- 是否改 schema：否，表已有字段。
- 是否迁移数据：否。
- 是否影响 JSON：是；legacy JSON 可兼容可选字段。
- 是否影响 LAN sync：是，push/pull 更完整。
- 验证方式：导入旧 JSON、保存任务后元数据不被清空、LAN push 含 version。
- 建议 commit message：`fix(windows): preserve task sync metadata`

### Step 4：LAN daily placements 对齐 iOS/Mac server

- 目标：Windows 拉取/推送今日任务 placement。
- 修改文件：`windows-tauri/src/services/lanSyncService.ts`、`windows-tauri/src/repositories/plannerRepository.ts`、Rust daily commands 如需批量 upsert。
- 是否改 schema：不一定。
- 是否迁移数据：否。
- 是否影响 JSON：否。
- 是否影响 LAN sync：是。
- 验证方式：Mac/iOS 添加今日任务后 Windows pull 可见；Windows 移除/排序后 iOS pull 可见。
- 建议 commit message：`fix(windows): sync daily board placements over lan`

### Step 5：备份恢复校验和 JSON 文案收口

- 目标：避免用户误解 JSON/backup 覆盖范围。
- 修改文件：`windows-tauri/src-tauri/src/db.rs`、`windows-tauri/src/components/SettingsPanel.tsx`、`docs/windows-tauri-development-spec.md`。
- 是否改 schema：否。
- 是否迁移数据：否。
- 是否影响 JSON：文案或 v2 设计。
- 是否影响 LAN sync：否。
- 验证方式：旧库/新库备份恢复提示正确，设置页文案准确。
- 建议 commit message：`docs(windows): clarify data portability boundaries` 或 `fix(windows): validate extended sqlite backup tables`
