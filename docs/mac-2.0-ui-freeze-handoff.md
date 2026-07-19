# mac 2.0 交接文档（Kimi → Codex）

> 交接时间：2026-07-19 ｜ 交接方：Kimi（iOS 端 UI / 前端负责人）
> 接收方：Codex（mac/桌面端 + 服务端 + 同步链路负责人）
> 桌面端代码：`windows-tauri/`（Tauri 跨平台应用，mac 2.0 即其 macOS 产物）

---

## ⛔ UI 冻结声明（最高优先级）

**mac 端与 iOS 端 UI 自 2026-07-19 起双双冻结。** iOS 端已按 mac 2.0 的产品形态
逐屏复刻并与 owner 验收定稿，双端现在是同一套产品语言。没有 owner 的明确指令：

- **不要调整 mac 端任何页面布局、样式、配色、组件结构；**
- mac 端若确有 UI 变更（owner 指令），必须同步告知 Kimi——iOS 需要跟随复刻，
  否则双端形态会漂移；
- 修 bug 只改数据/逻辑层，不动视图呈现。

---

## 一、产品定位与数据主权

- **mac 2.0 是全产品唯一数据源**：空间（Space）→ 分支（Branch/Module）→ 任务（Task）
  → Step 的领域模型以 mac 端为准；iOS/Android/Windows 都是它的同步客户端。
- 领域模型关键字段：`spaceID / spaceModuleID / cycleID / parentTaskID / stepOrder`。
- 同步契约：载荷 v3 语义（`cycle_id` 可双向流动），服务端 schema v5
  （含 `tasks.cycle_id` 迁移）。改任何一端字段必须三端（mac/服务端/客户端）一起改。

## 二、桌面端结构速览（`windows-tauri/`）

- `src/v2/`：2.0 页面层 —— `Shell.tsx`（壳/导航）、`CyclePage.tsx`（周期+甘特）、
  `DataPage.tsx`（数据+周期汇报）、`SpacePage.tsx` / `SpaceSheets.tsx`（空间/分支画布）、
  `TaskPage.tsx` / `TaskRow.tsx` / `TaskSheet.tsx`（任务）、`SettingsPage.tsx`（设置+主题）、
  `ContextPanel.tsx`（详情侧栏）。
- `src/domain/`：领域逻辑（周期推导、统计口径、排序规则）。
- `src/services/lanSyncV2.ts`：局域网同步客户端（v3 载荷）。
- `src-tauri/src/v2_store.rs`：Rust 侧存储；`lib.rs`：Tauri 命令层。
- 主题系统：强调色/背景色/前景色三槽，6 预设 + 自定义。**iOS 已 1:1 实装同一套
  （`IOSThemeManager`），mac 侧改主题机制请先知会。**

## 三、服务端运行要点（踩过的坑，务必读）

- 同步服务端 = mac 本机启动的 node 进程，工作目录 `server/`，数据库在
  `~/Library/Application Support/Seqra/seqra.sqlite`。
- **已知大坑**：mac 端迁移换库后，旧 node 进程可能继续持有已 unlink 的旧库 inode，
  造成"服务端写的库"和"mac 端读的库"分裂——表现为客户端拉到过时数据。
  排查数据不一致时**第一件事**：`lsof` 确认 node 进程打开的 sqlite 文件路径与 mac 端一致，
  必要时杀掉重启服务端进程。
- schema 迁移在 `server/src/schema.js`（当前 v5）；同步路由 `server/src/routes/sync.js`。

## 四、待修问题（owner 已明确归 Codex）

1. **配对成功但拉取失败（服务端 500）**：iOS 扫码配对成功，拉取任务报 500。
   查 `server/src/routes/sync.js` 在 v5 schema 下的读取/序列化异常。
2. **双端数据不一致**：owner 在 mac 新建 2 个空间项目并移动了任务，但 iOS 拉到的是
   "1.x 导入适配版"旧数据。优先按第三节的 inode 分裂坑排查；再查 mac 端写库路径与
   服务端读取口径是否指向同一文件。需要 mac 端改动时直接改，但**不要动 UI**。
3. **数据层排序稳定性**（配合项）：iOS 视图层已加全序 tiebreaker；若滑动抖动仍复现，
   查同步合并是否重排了存储侧顺序（iOS 拉取已改为冲突感知合并，不再先清空重建）。

## 五、跨端一致性守则

- 统计口径（周期统计、完成率、逾期）、排序规则、汇报文本格式以 mac 端实现为准，
  iOS 是复刻方；**mac 改口径 = iOS 必须同步**，请在 PR/提交说明里显式标注。
- 任务状态四色语义（灰/蓝/黄/绿）与甘特条着色规则双端已对齐，勿单边调整。
- 回收站 15 天自动彻底清除、今日重点(DailyPlacement)语义等均为双端共识行为。

## 六、相关文档

- `docs/ios-2.0-ui-freeze-handoff.md`：iOS 端交接（同批次，含 iOS 代码地图与 UI 约定）
- `docs/ios-2.0-foundation-handoff.md`：iOS 数据层交接（含服务端 v5 / 同步 v3 细节）
- `docs/Seqra-2.0-Final-Architecture.md`、`docs/Seqra-2.0-Product-Design.md`：2.0 架构与产品定义
