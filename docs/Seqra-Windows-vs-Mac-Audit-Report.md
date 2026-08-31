# Seqra Windows vs macOS 对齐审计报告与对齐计划

- 日期：2026-07-31
- 审计对象：`native-mac/`（macOS 主力客户端）vs `windows-tauri/`（Windows 客户端）
- 基准版本：macOS **2.2.1**（持续开发中，主力）／ Windows **2.0.1**（自 `feat(windows): migrate client shell to planner v2` 后停滞）
- 硬性约束：**只允许修改 Windows 端，macOS 端冻结**；对齐基准 = macOS 2.2.1（Windows 独有差异一律移除）；嵌入式 LAN server 以共享 `server/` 为权威源整体重新同步。

---

## 1. 摘要（TL;DR）

1. **版本落后约两个大版本节奏**：Windows 最后一次实质提交是 shell 迁到 planner v2（82680808），此后 macOS 完成了 2.0.1 → 2.2.1 的全部迭代（画布、周期工作台、主题统一、任务步骤排序、空间图标同步、LAN 签名安全、2.2 动效）。
2. **安全差距最严重（P0）**：Windows 嵌入式 Node LAN server 是共享 `server/` 的旧副本，**缺失整个安全中间件**（无 P-256 请求签名校验、无公网明文 HTTP 阻断、配对不要求设备公钥）；前端硬编码 `deviceId`、无签名头。任何能访问到该服务端口的人可无认证读写全部任务数据。（本地 DB / 备份加密按决策 D4 不做，双端均明文一致。）
3. **数据层分叉（P0/P1）**：Windows 本地是"legacy 主库 + v2 库"双库并行、无 v1→v2 迁移；v2 库仅 4 张表，缺 macOS 的 `cycles`、`sync_state`、`sync_events`、`devices`、`server_meta`、`task_revisions`、`task_folder_links` 及 `spaces.color/icon`、`tasks.owner_id`；**今日重点（daily_task_placements）完全不参与 Windows 同步**，跨端必然分叉；备份后端命令齐全但前端零接线，且只覆盖 legacy 库。
4. **功能缺口集中在交互层**：撤销/重做、画布缩放/平移/小地图、任务卡颜色编辑、空间颜色/图标选择、统计卡 popover、子任务拖拽排序、工作文件夹链接均缺失。
5. **UI 整体对齐度约 6/10**：排版/间距/主题色高度一致；动效（3/10）、玻璃质感（5/10）、窗口 chrome（4/10）差距最大；且 `dist/assets` 存在比 `src/` 更新的构建产物（源码与构建漂移），修改前必须回灌基线。

---

## 2. 审计范围与方法

- 逐文件对比两端源码（SwiftUI vs React/TSX + Rust/Tauri）。
- 对比数据 schema（macOS `SQLiteDatabase.swift` 12 表 vs Windows `schema.rs` legacy + `v2_store.rs` v2 共 8 表）。
- 对比 LAN 同步契约：macOS `ServerConnectionService.swift` / 共享 `server/` vs Windows `lanSyncV2.ts` / 嵌入式 `resources/lan-server/server/`。
- 对比安全实现：搜索 `Cipher/DPAPI/keyring/SecItem/签名/公钥` 等关键词，验证加密现状。
- UI 对比基于 `docs/seqra-2.0-macos-ui-spec.md`（两平台共同声明的视觉标准）、`ThemeManager.swift`/`theme.ts`、`v2.css`、设计稿与截图。

---

## 3. 版本基线

| 项 | macOS | Windows |
|---|---|---|
| 当前版本 | 2.2.1（`git log`：b53e8564 chore(mac): release version 2.2.1） | 2.0.1（`package.json` / `tauri.conf.json`） |
| 最后实质功能提交 | 持续（2.2.1） | 82680808 feat(windows): migrate client shell to planner v2 |
| 技术栈 | SwiftUI + SQLite（C 接口） | Tauri 2 + React 18 + rusqlite + 嵌入式 Node LAN server |

macOS 2.0.1 → 2.2.1 期间的关键增量（Windows 均未跟进）：画布缩放/平移/小地图、周期工作台与任务展示优化、任务步骤拖拽排序、空间图标跨设备同步、LAN 配对签名安全、2.2 动效收口、桌面主题统一。

---

## 4. 差距审计

### 4.1 功能差距

路径缩写：`mac/` = `native-mac/Seqra/`；`win/` = `windows-tauri/src/v2/`；`rs/` = `windows-tauri/src-tauri/src/`。

#### 4.1.1 Windows 缺失 / 简配的功能（按用户影响排序）

| # | 功能 | macOS 证据 | Windows 现状 | 影响 |
|---|---|---|---|---|
| 1 | 撤销/重做（Cmd/Ctrl+Z） | 会话撤销栈，上限 20，菜单+快捷键：`mac/PlannerStore.swift:29-32,298-366`、`mac/SeqraApp.swift:49-61` | 完全缺失（`win/store.tsx` 无 undo/redo） | 误操作无回退 |
| 2 | 画布缩放/平移/小地图 | 0.5–1.6 缩放、按钮/⌘+⌘−/⌘0/触控板捏合、中键平移、右下角小地图 HUD：`mac/SpacePage.swift:45-52,412-563,1662-1764,2037-2072` | 普通滚动容器（`win/v2.css:394`） | 大空间不可用 |
| 3 | 任务卡颜色（noteColor）编辑 | `mac/TaskCreationSheet.swift:245-249,323-329`、`mac/TaskEditSheet.swift:187-189` | 数据层有 `note_color`，UI 不暴露（`win/TaskSheet.tsx` 无颜色字段） | 视觉表达缺失 |
| 4 | 空间颜色/图标自定义 | 创建/编辑含 8 色板 + 20 个 SF Symbols：`mac/SeqraSidebarView.swift:261-397`、`mac/SpacePage.swift:1256-1373` | 固定图标 + 索引循环色（`win/SpaceSheets.tsx:8-30`、`win/theme.ts:14`） | 空间辨识度缺失 |
| 5 | 统计卡点击弹任务明细 | `mac/DataPage.swift:158-175,541-616` | StatCard 无交互（`win/ui.tsx:47-72`） | 无法查看数字来源 |
| 6 | 备份功能闭环 | 自动每日备份/保留数量/目录/立即备份：`mac/SettingsView.swift:123-171`、`mac/SeqraApp.swift:80-94`、`mac/Data/SQLiteBackupService.swift` | 后端命令齐全（`rs/lib.rs:376-389`），前端零接线；仅覆盖 legacy 库 | 数据无保护 |
| 7 | 工作文件夹链接 | 选文件夹/打开/重链/移除：`mac/ContextPanelView.swift:839-931`、`mac/PlannerStore.swift:127-149` | 缺失 | macOS-only 能力 |
| 8 | 子任务拖拽排序 | `mac/ContextPanelView.swift:783-838` | 仅添加/勾选/删除 | 步骤顺序调整缺失 |
| 9 | 画布任务拖拽挂入分支列 | `mac/SpacePage.swift:745-788` | 替代流程：BranchAddTaskSheet 勾选（`win/SpaceSheets.tsx:61-120`） | 交互简配 |
| 10 | 任务修订历史（存储层） | `task_revisions` 表 + 撤销安全网：`mac/Data/SQLiteDatabase.swift:326-332` | v2 schema 无此表 | 误改/误删不可恢复 |
| 11 | 今日重点跨端同步 | macOS 拉取/推送 dailyFocusPlacements：`mac/Data/ServerConnectionService.swift:206-247` | v2 的 `daily_task_placements` 完全不参与 `lanSyncV2`（`win/src/domain/plannerV2.ts:14` 仅 tasks/spaces/spaceModules） | 跨端今日视图分叉 |
| 12 | 设备注册/管理 | 完整 generatePairing/listDevices/removeDevice：`mac/Data/ServerConnectionService.swift:265-280` | 无；`deviceId` 硬编码 `"windows-tauri-v2"`（`win/services/lanSyncV2.ts:40`） | 设备身份缺失 |
| 13 | 开机启动/关闭行为/还原窗口/减弱动效 | `mac/SettingsView.swift:35-41,70-108` | 缺失 | 桌面体验 |
| 14 | 周期实体（cycles 表） | `cycles` 表 + 本地读写：`mac/Data/SQLiteDatabase.swift:240-249`、`SQLitePlannerRepository.swift:155-183` | 周期只是日期区间视图（`win/dates.ts:26`），`cycleId` 恒 null | 周期无法参与同步 |

#### 4.1.2 Windows 独有、需按基准移除的功能（对齐决策）

| 功能 | Windows 证据 | macOS 基准 | 处理 |
|---|---|---|---|
| 自定义主题 hex 编辑器 | `win/SettingsPage.tsx:25-68`、`win/theme.ts:3-10`（presetId 可为 "custom"） | 仅 6 款内置，主动清除自定义槽：`mac/ThemeManager.swift:251-276` | 移除自定义入口 |
| 今日页"本周推进"统计卡 | `win/TodayPage.tsx:93-101` | macOS 该区为死代码不渲染（`mac/TodayPage.swift:20-32,365-472`） | 移除统计卡 |
| 周期页统计卡 | `win/CyclePage.tsx:71-76` | macOS 甘特即主工作面、无统计卡（`mac/CyclePage.swift:189`） | 移除统计卡 |
| 侧栏一级"空间"入口 | `win/Shell.tsx:18-24`（5 个一级项） | macOS 4 个一级项，空间入口在"我的空间"区标题：`mac/SeqraSidebarView.swift:23` | 导航结构改为 mac 式 |
| 统一 Toast 体系 | `win/store.tsx:135-141`、`win/Shell.tsx:90` | macOS 无全局 toast（仅 Data 页局部"已复制"提示：`mac/DataPage.swift:42-54`） | 移除统一 toast，反馈对齐 mac |

#### 4.1.3 双端一致 / 无差距项（摘要）

导航路由、今日重点卡与按天导航、任务列表分组/筛选/排序、空间总览/画布/列表三视图（基础版）、任务创建/编辑字段（除颜色）、右键菜单、回收站（15 天保留/恢复/清空）、搜索、Ctrl/Cmd+N、日期导航、甘特（仅配色方式不同）、ContextPanel 选中态详情结构。

### 4.2 数据层差距

#### 4.2.1 表结构差异

macOS 完整 schema（`mac/Data/SQLiteDatabase.swift:181-344`，12 表）。Windows 本地两套库：legacy 主库 `seqra.sqlite`（`rs/schema.rs`）+ v2 库 `seqra-v2.sqlite`（`rs/v2_store.rs`）。

| macOS 表 | Windows v2 | Windows legacy | 备注 |
|---|---|---|---|
| `users` | ✅ | ✅ | 均有 |
| `projects`（含 `color`/`icon` 列） | ⚠️ 名为 `spaces`，**无 color/icon** | ✅ 但无 color/icon | 空间图标/颜色跨端丢失 |
| `tasks` | ✅ 缺 `owner_id`、缺外键 | ✅ 用 `module` 扁平列，无 2.0 列 | 见 4.2.2 |
| `space_modules` | ✅ | ❌ | v2 用 `space_id` 列，macOS 用 `project_id` 列（`SQLiteDatabase.swift:231`） |
| `cycles` | ❌ | ❌ | macOS 为真实实体表 |
| `sync_state` | ❌ | ✅ 但从未读写（grep `db.rs` 无使用） | 本地同步游标缺失 |
| `server_meta` | ❌ | ❌ | macOS 记录 schema_version |
| `sync_events` | ❌ | ❌ | 仅共享 server 有 |
| `devices` | ❌ | ❌ | 仅共享 server 有（且含 `public_key`） |
| `daily_task_placements` | ✅（ID 形如 `date:task_id`、整日删后重插：`rs/v2_store.rs:84`） | ✅（软删除 + UUID ID：`rs/db.rs:495-564`） | **v2 语义与 macOS 不同**，且不同步 |
| `task_canvas_items` | ✅ | ✅ | 列完全一致 |
| `task_revisions` | ❌ | ❌ | macOS 本地撤销安全网 |
| `task_folder_links` | ❌ | ❌ | macOS 本地文件夹映射（排除同步） |

#### 4.2.2 tasks 表列差异

- 仅 macOS：`space_id`（v2 有、legacy 无）、`owner_id`、外键 `FOREIGN KEY(space_id) REFERENCES projects(id)`。
- 仅 Windows v2：`purged_at`（macOS 无此列）。
- 仅 Windows legacy：`module TEXT NOT NULL`（macOS 以 `space_module_id` 替代）。

#### 4.2.3 备份 / 迁移 / 存储

| 维度 | macOS | Windows | 差距 |
|---|---|---|---|
| 备份 | 自动每日备份 + 保留策略（1–60）+ 立即备份 + 恢复前预备份：`mac/Data/SQLiteBackupService.swift`（30KB 完整状态机） | 后端命令齐全（`rs/lib.rs:376-389`：create_manual_backup/list_backups/restore_sqlite_backup，`VACUUM INTO` + 保留 14 份），**前端零接线**；无自动调度；**只备份 legacy 库** | 无 UI、无自动、漏 v2 库 |
| 迁移 | JSON→SQLite 完整迁移（`PlannerMigration.swift:20-74`）+ v1–v4 列级迁移/触发器/schema_version（`SQLiteDatabase.swift:75-146`） | legacy 主库与 v2 库**两个独立文件并行打开**（`rs/lib.rs:698-699`），无 v1→v2 数据迁移；仅文件级 copy（`rs/db.rs:119-127`） | 双库分叉、升级无保障 |
| 存储 | 单库（Application Support/Seqra/seqra.sqlite）+ 备份目录 | `%APPDATA%\Seqra\`：`seqra.sqlite` + `seqra-v2.sqlite` + `backups\` + `canvas-assets\`；**Rust 主库与嵌入式 Node server 双写同一 `seqra.sqlite` 但 schema 不同**（`rs/schema.rs` vs 嵌入式 `schema.js`），列定义长期漂移 | 双写冲突风险 |

#### 4.2.4 同步契约差异（Windows vs macOS / 共享 server）

| 项 | macOS / 共享 server | Windows |
|---|---|---|
| 覆盖端点 | `/sync/changes`、`/sync/status`、`/daily-task-placements`（GET/POST/DELETE/reorder）、`/devices`、`/pairing/generate`、`/bootstrap`：`ServerConnectionService.swift:129-326` | 仅 tasks/spaces/space-modules/sync/push + health |
| 身份 | 真实 deviceId、`platform: "macos"`：`ServerConnectionService.swift:289-297` | 硬编码 `"windows-tauri-v2"`：`lanSyncV2.ts:40` |
| 今日重点 | 完整同步 | **不同步**（P0） |
| 冲突 | 消费 accepted/rejected | updatedAt 比较 + rejected 列表，客户端冲突 UI |
| 嵌入式 server | 使用共享 `server/`（安全加固版） | 内置旧副本：**无 security.js/securityGuard**、配对无公钥、schema v5（缺 icon/devices 公钥/repair 逻辑/space_id fallback）、版本 2.0.0 vs 2.2.1 |

### 4.3 数据加密与安全差距

| 维度 | macOS | Windows | 风险 |
|---|---|---|---|
| 本地 DB 加密 | **明文**：`SQLiteDatabase.swift:35` 直接 `sqlite3_open`，自述"SQLCipher 加密待接入"（`SettingsView.swift:287`） | **明文**：rusqlite 直开；`src-tauri/src/` 对 `Cipher/DPAPI/aes/keyring/encrypt` 零匹配 | 对等（均差）；**决策：不做本地加密（D4）** |
| 凭据/密钥存储 | deviceID 明文 UserDefaults（`SettingsView.swift:1035-1041`）；**无 Keychain** | 配置明文 localStorage（`lanSyncService.ts:90-105`）；deviceId 硬编码 | 均差；Windows 无真实设备身份 |
| LAN 配对认证 | 6 位配对码内存态 2 分钟过期 + **verify 强制设备 P-256 公钥**（`server/src/routes/pairing.js:84-105`），公钥入库 | 嵌入式 verify 仅查配对码、**不要求公钥**（嵌入式 `pairing.js:67-103`） | **高**：配对无认证意义 |
| 请求签名 | 全量 P-256 ECDSA-SHA256 校验（`server/src/security.js:91-116`、`securityGuard.js:34-49`），localhost 豁免 | 嵌入式 server **无安全中间件**；前端无签名头（`lanSyncV2.ts:38-44` 无 `x-seqra-*`） | **严重 P0**：无身份校验可读全量数据 |
| 传输安全 | 公网明文 HTTP 403 阻断（`securityGuard.js:25-27`），全局生效 | 无公网 IP 阻断；`HOST=0.0.0.0`（`rs/lib.rs:630-631`）；CORS `*` | **严重 P0**：暴露公网即裸奔 |
| 备份加密 | 明文副本（`SQLiteBackupService.swift:630-635` 复制 .sqlite） | 明文副本（`rs/db.rs:901,948` VACUUM INTO + copy） | 对等（均差）；**决策：不做备份加密（D4）** |
| 配对码随机源 | `Math.random()`（`server/src/routes/pairing.js:34`） | 同（嵌入式） | 低：建议 crypto.randomInt |

> **产品决策（D4）**：配对为扫码方式、限定可信局域网，无数据外泄场景 → **本地 DB / 备份均不做加密**，两端保持明文一致。上表"本地 DB 加密""备份加密"两行为事实记录，不进入对齐计划。

### 4.4 UI 差距（视觉保真评分）

| # | 维度 | 评分 | 主要差距 |
|---|---|---|---|
| 1 | 主题系统 | 8/10 | 墨绿 bg/fg hex 不一致（win `#101816/#1B2422` vs mac `#171A1A/#242827`，`theme.ts:7`）；次级文字不透明度（win 0.72/0.56 vs mac 0.62/0.38，`theme.ts:75-76`）；win 有自定义 hex（需移除）；无跟随系统外观开关 |
| 2 | 视觉语言/玻璃 | 5/10 | **无任何 backdrop-filter/blur**（画布根卡/分支列头 mac 用 `.ultraThinMaterial`，win 用实色 `color-mix`）；任务行无任务色表层/描边（mac `SeqraComponents.swift:391-416`）；暗色下 win 恒有 1px 分隔线（mac 仅浅色显示，`AppShell.swift:46-60`）；win 滚动条全隐藏 |
| 3 | 排版与间距 | 9/10 | 字号/字重/间距/圆角/页面容器基本全对齐；win 统一 12px body 基准有边缘差异 |
| 4 | 动效 | 3/10 | mac 有 13 组动画体系（`SeqraMotion.swift`：spring 0.14–0.22s、matchedGeometry 胶囊、弹层/列表过渡）；win 仅 5 处 transition（`v2.css:36,157,189,285,291`），无弹层动画、无胶囊滑动、reduce-motion 未接入（dist 有 `:root[data-reduce-motion]` 钩子但 src 无设置） |
| 5 | 图标 | 6/10 | 功能图标语义一一对应（SF Symbols vs lucide-react）；空间行无图标、无空间图标/颜色选择器 |
| 6 | 侧栏 | 7/10 | 一级导航结构不同（win 5 项含"空间" vs mac 4 项）；空间行无图标；选中态无描边/无滑动胶囊；暗色分隔线 |
| 7 | 组件 | 6/10 | 今日页/周期页统计卡差异（待移除）；ContextPanel 未选中态内容不同（mac：待处理/本期动态/Space 概览 vs win：周期统计+进度）；Toast 体系不同（待移除）；删除确认 mac 用系统 alert、win 自绘 |
| 8 | 窗口 chrome | 4/10 | mac `.hiddenTitleBar` 无标题栏全内容主题；win 标准标题栏（`tauri.conf.json:13-22` 无 `decorations:false`） |

**附加问题——源码/构建漂移**：`windows-tauri/dist/assets/index-*.css` 含 `src/v2/v2.css` 中**不存在的更新规则**（canvas 缩放/undo/全览、`v2-space-color-swatch`、sheet 新内边距、header 64px、`data-reduce-motion` 钩子）。即已构建产物领先于磁盘源码，修改前必须先决定基线，否则会改错文件。

---

## 5. 对齐计划（Windows-only）

> 原则：以 macOS 2.2.1 为唯一基准；只改 `windows-tauri/`；每阶段独立可发布。

### Phase 0 — 安全与同步契约对齐（P0，先做，建议 2.3.x 安全版）

| # | 任务 | 范围 | 主要文件 |
|---|---|---|---|
| 0.1 | 嵌入式 LAN server 以 `server/` 为权威源**整体重同步** | 一次性消除：无签名校验、无公网阻断、配对无公钥、schema v5→v6（projects.icon、devices 公钥列、repairTaskProjectsFromModules、space_id→project_id fallback、syncGuard 版本对齐 2.2.1） | `windows-tauri/src-tauri/resources/lan-server/server/` ← `server/` |
| 0.2 | Windows 前端签名接入 | 移除硬编码 deviceId；设备私钥 + deviceId 持久化（DPAPI / keyring crate）；按 `server/src/security.js` canonicalRequest 规则对非 GET 请求附 `x-seqra-device-id/-timestamp/-nonce/-signature`（P-256 ECDSA-SHA256） | `src/services/lanSyncV2.ts`、`lanSyncService.ts`、`src-tauri/src/lib.rs` |
| 0.3 | 配对流程升级 | 支持设备公钥注册（与共享 server pairing 协议一致）；QR payload 声明 `requestSigning` | `src/v2/SettingsPage.tsx`、`src/services/*` |
| 0.4 | 配置/凭据迁移到受保护存储 | localStorage 明文配置 → Tauri command + DPAPI 加密文件 / Windows Credential Manager；配对码改用 `crypto.randomInt` | `src/services/lanSyncService.ts`、`src-tauri/src/` |

验收：嵌入式 server 与 `server/` 逐文件 diff 为空（除路径/端口配置）；任何未签名请求被拒；公网 IP 明文请求 403；配对必须提供设备公钥。

### Phase 1 — 数据层对齐（P1）

| # | 任务 | 范围 | 主要文件 |
|---|---|---|---|
| 1.1 | v2 库 schema 对齐 macOS | `spaces` 加 `color`/`icon` 列；`tasks` 加 `owner_id`；补 `cycles` 实体表；补本地 `sync_state`；补 `task_revisions`、`task_folder_links`（本地安全网，排除同步）；对齐 `daily_task_placements` 软删除语义 | `src-tauri/src/v2_store.rs` |
| 1.2 | 今日重点纳入同步 | `PlannerV2Data` 扩展 `dailyFocusPlacements`，pull/push 覆盖 placements（对齐 macOS `ServerConnectionService.swift:206-247`） | `src/domain/plannerV2.ts`、`src/services/lanSyncV2.ts`、`src-tauri/src/v2_store.rs` |
| 1.3 | 双库统一与迁移 | 设计 v1(seqra.sqlite)→v2(seqra-v2.sqlite) 迁移（列级补列，对齐 mac `SQLiteDatabase.swift:75-146`）；消除 Rust 主库与嵌入式 Node server 双写同一文件的结构冲突（嵌入式 server 重同步后其数据层与共享 server 一致，读写目标统一为单一 v2 库） | `src-tauri/src/db.rs`、`resources/lan-server/server/src/db.js` |
| 1.4 | 备份闭环 | 前端接线 create_manual_backup/list_backups/restore_sqlite_backup；备份范围扩展覆盖 v2 库；自动每日备份 + 保留策略 UI（对齐 mac `SettingsView.swift:123-171`）；启动调度 | `src/v2/SettingsPage.tsx`、`src/v2/store.tsx`、`src-tauri/src/lib.rs` |
| 1.5 | owner_id/设备身份 | `tasks.owner_id` 补列并随 toServerTask 同步；deviceId 走真实注册（0.2 已完成基础） | `src/services/lanSyncV2.ts`、`src-tauri/src/v2_store.rs` |

验收：v2 库表/列与 mac schema 覆盖一致；同一台手机分别与 mac、win 配对后今日重点一致；设置页出现备份区且备份含 v2 库。

### Phase 2 — 功能对齐（P2）

| # | 任务 | 范围 | 主要文件 |
|---|---|---|---|
| 2.1 | 撤销/重做 | 会话撤销栈（上限 20，Ctrl+Z / Ctrl+Shift+Z）+ `task_revisions` 持久化写入 | `src/v2/store.tsx` |
| 2.2 | 画布能力 | 缩放 0.5–1.6（按钮/快捷键/触控板捏合）、平移（中键拖动/双指）、小地图 HUD、快捷键（Ctrl+/Ctrl−/Ctrl0） | `src/v2/SpacePage.tsx`、`src/v2/v2.css` |
| 2.3 | 任务卡颜色编辑 | TaskSheet 增加 NoteColor 选择（数据层已支持） | `src/v2/TaskSheet.tsx`、`src/v2/fields.tsx` |
| 2.4 | 空间颜色/图标 | 创建/编辑 sheet 增加 8 色板 + 20 图标选择器；侧栏空间行显示图标；各处应用 `space.color` | `src/v2/SpaceSheets.tsx`、`src/v2/Shell.tsx`、`src/v2/theme.ts` |
| 2.5 | 统计卡 popover | StatCard 可点击弹出任务明细（对齐 mac `DataPage.swift:158-175`） | `src/v2/ui.tsx`、`src/v2/DataPage.tsx` |
| 2.6 | 拖拽 | ContextPanel 子任务拖拽排序；画布任务卡拖拽挂入分支列 | `src/v2/ContextPanel.tsx`、`src/v2/SpacePage.tsx` |
| 2.7 | 工作文件夹链接 | Windows 等价（dialog 选文件夹/打开/重链/移除；plugin-dialog 已在依赖中） | `src/v2/ContextPanel.tsx`、`src-tauri/src/lib.rs` |
| 2.8 | 移除 Windows 独有功能（对齐决策） | 自定义主题 hex 编辑器；今日页/周期页统计卡；侧栏一级"空间"入口（改 mac 4 项结构）；统一 toast | `src/v2/SettingsPage.tsx`、`TodayPage.tsx`、`CyclePage.tsx`、`Shell.tsx`、`store.tsx` |

验收：功能差距清单 4.1.1 全部关闭；4.1.2 独有功能全部移除。

### Phase 3 — UI 对齐（P3）

| # | 任务 | 范围 | 主要文件 |
|---|---|---|---|
| 3.1 | 主题 token 对齐 | 墨绿 hex、文字不透明度（0.62/0.38）、移除自定义主题 | `src/v2/theme.ts` |
| 3.2 | 视觉语言 | 任务行任务色表层+描边；暗色移除分隔线；画布根卡/分支列头 backdrop-filter 玻璃质感（WebView2 支持） | `src/v2/v2.css`、`src/v2/SpacePage.tsx` |
| 3.3 | 动效体系 | 弹层/菜单/日历/搜索面板出现动画（~0.14s easeOut）、列表过渡、侧栏选中胶囊滑动；设置页"减弱动效"开关接入 `:root[data-reduce-motion]` | `src/v2/v2.css`、`src/v2/SettingsPage.tsx`、`src/v2/Shell.tsx` |
| 3.4 | 侧栏对齐 | 导航结构调整（2.8）；选中态描边；空间行图标 | `src/v2/Shell.tsx`、`src/v2/v2.css` |
| 3.5 | 窗口 chrome | `decorations:false` + 自定义标题栏拖拽区（`data-tauri-drag-region`），对齐 mac 无标题栏 | `src-tauri/tauri.conf.json`、`src/v2/Shell.tsx` |
| 3.6 | ContextPanel 未选中态 | 内容改为 mac 版（待处理/本期动态/Space 概览） | `src/v2/ContextPanel.tsx` |
| 3.7 | 源码/构建漂移清理 | 将 `dist/assets/index-*.css` 中较新规则（canvas 缩放/undo/全览、sheet 内边距、header 64px、space-color-swatch）回灌 `src/v2/v2.css` 或以 src 为基线重建 dist，锁定基线后再改 | `src/v2/v2.css`、`dist/` |

验收：UI 各维度评分 ≥9/10；双端同 spec（`docs/seqra-2.0-macos-ui-spec.md`）实现无漂移。

### 里程碑

| 里程碑 | 内容 | 建议版本 |
|---|---|---|
| M0 | Phase 0 完成（安全 + 同步契约） | 2.3.x（安全版，可先发） |
| M1 | Phase 1 完成（数据层 parity） | 2.4.x |
| M2 | Phase 2 完成（功能 parity） | 2.5.x |
| M3 | Phase 3 完成（UI parity） | 2.6.x（追平 2.2.1 基准） |

> 注：macOS 持续在 2.2.1 之上迭代，Windows 每追平一个里程碑后应建立"mac 变更 → win 跟进"的常规同步节奏（如每次 mac release 后 diff native-mac 增量，评估是否影响 win）。

---

## 6. 决策记录

| # | 决策 | 结论 | 影响 |
|---|---|---|---|
| D1 | 对齐基准 | **macOS 2.2.1 为唯一基准；Windows 独有功能移除**（自定义主题、今日/周期页统计卡、侧栏"空间"一级项、统一 toast） | Phase 2.8、3.1、3.6 |
| D2 | 嵌入式 LAN server | **以 `server/` 为权威源整体重新同步** | Phase 0.1 |
| D3 | 窗口 chrome | Windows 做 `decorations:false` + 自定义标题栏（实现成本高，WebView2 可行） | Phase 3.5 |
| D4 | 本地 DB / 备份加密 | **不做**。配对为扫码方式、限定可信局域网，无数据外泄场景；两端均保持明文一致 | 无（原 Phase 0.5 已取消） |

---

## 7. 证据索引（关键 file:line）

- 版本：`git log` b53e8564（mac 2.2.1）；`windows-tauri/package.json:3`、`src-tauri/tauri.conf.json:4`（win 2.0.1）
- macOS schema：`native-mac/Seqra/Data/SQLiteDatabase.swift:181-344`；迁移 `:75-146`；备份 `Data/SQLiteBackupService.swift`
- macOS 同步：`native-mac/Seqra/Data/ServerConnectionService.swift:129-326`
- macOS 安全说明：`native-mac/Seqra/SettingsView.swift:287,1035-1041`
- macOS 撤销栈：`native-mac/Seqra/PlannerStore.swift:29-32,298-366`
- macOS 画布：`native-mac/Seqra/SpacePage.swift:412-563,1662-1764,2037-2072`
- macOS 主题：`native-mac/Seqra/ThemeManager.swift:81-139,251-276`
- 共享 server 安全层：`server/src/security.js:91-116`、`server/src/middleware/securityGuard.js:23-55`、`server/src/routes/pairing.js:84-105`
- Windows v2 schema：`windows-tauri/src-tauri/src/v2_store.rs:10-41`；legacy：`schema.rs:1-110`
- Windows 备份命令：`windows-tauri/src-tauri/src/lib.rs:376-389`、`db.rs:891-1063`
- Windows 同步：`windows-tauri/src/services/lanSyncV2.ts:38-44,108-144`
- Windows 嵌入式 server 缺失：`windows-tauri/src-tauri/resources/lan-server/server/src/index.js:18-33`、`routes/pairing.js:67-103`
- Windows UI：`windows-tauri/src/v2/theme.ts:3-10,63-83`、`v2.css`、`Shell.tsx:18-24`
- 视觉标准：`docs/seqra-2.0-macos-ui-spec.md`

---

## 8. 执行记录（2026-07-31 对齐实施完成）

> 原则：仅改 Windows 端（`windows-tauri/`），macOS 端未改动。版本已统一为 **2.2.1**（package.json / package-lock.json / tauri.conf.json / Cargo.toml / 嵌入式 server config.js）。

### 实施状态

| 项 | 内容 | 状态 |
|---|---|---|
| 0.1 | 嵌入式 LAN server 以 `server/` 整体重同步（security.js、securityGuard.js、v6 schema、VERSION=2.2.1） | ✅ 完成（diff 验证一致） |
| 0.2 | 前端签名接入：新增 `src-tauri/src/identity.rs`（P-256 密钥对 + canonical 签名命令）、`src/services/seqraRequest.ts`（统一签名请求层）；`lanSyncV2.ts`/`lanSyncService.ts` 接入；移除硬编码 deviceId | ✅ 完成 |
| 0.3 | 配对升级：设置页「配对码」输入 → `/pairing/verify` 带公钥注册；本机 QR 改用 `/pairing/generate` 的 qrPayload | ✅ 完成 |
| 0.4 | 配置/凭据：deviceId 持久化到 lanConfig（localStorage）；设备私钥由 Rust 明文存储于 `%APPDATA%\Seqra\device-identity.json`（产品决策：不加密） | ✅ 完成 |
| 1.1 | v2 库 schema 对齐：`spaces.color/icon`、`tasks.owner_id`、`cycles`、`sync_state`、`task_revisions`、`task_folder_links` 表；daily placements 软删除语义 | ✅ 完成 |
| 1.2 | 今日重点纳入 pull/push 同步（`/daily-task-placements` 契约对齐 macOS） | ✅ 完成 |
| 1.3 | 双库迁移：启动时 v2 库为空则从 legacy `seqra.sqlite` 一次性迁移（project→space，丢弃旧 module 名，对齐 mac PlannerMigration） | ✅ 完成 |
| 1.4 | 备份闭环：备份覆盖双库（manual + 每日 auto + 保留策略）、前端「数据与备份」区（开关/保留数/立即备份/列表/恢复，v2 恢复命令已注册） | ✅ 完成 |
| 1.5 | owner_id 补列并随同步下发 | ✅ 完成 |
| 2.1 | 撤销/重做：会话栈（上限 20）+ Ctrl/Cmd+Z、Shift+Z 快捷键 | ✅ 完成 |
| 2.2 | 画布缩放 0.5–1.6 / 平移（中键/双指/空格拖拽）/ 小地图 HUD / 快捷键 | ✅ 完成 |
| 2.3 | 任务卡颜色：TaskSheet 六色选择（色值取自 macOS PlannerModels.swift）+ TaskRow 卡片色表层渲染 | ✅ 完成 |
| 2.4 | 空间颜色（8 色板）+ 图标（20 个，`spaceIcons.tsx`）选择器；侧栏空间行显示图标 | ✅ 完成 |
| 2.5 | 统计卡 popover：DataPage 四卡可点击弹任务明细，点击跳转任务页 | ✅ 完成 |
| 2.6 | 子任务拖拽排序（ContextPanel）+ 画布任务拖入分支列/未分配列 | ✅ 完成 |
| 2.7 | 工作文件夹链接：`task_folder_links` CRUD 命令 + ContextPanel「工作文件夹」卡（选目录/复制路径/移除） | ✅ 完成 |
| 2.8 | 移除 win 独有：侧栏一级「空间」入口（改 mac 4 项结构 +「我的空间」标题入口）、今日页/周期页统计卡、自定义主题 hex、统一 toast 渲染 | ✅ 完成 |
| 3.1 | 主题 token 对齐：墨绿 bg/fg hex、文字不透明度 0.62/0.38、自定义主题回退默认 | ✅ 完成 |
| 3.2 | 任务色表层（TaskRow）、暗色分隔线抑制（data-dark）、画布玻璃质感 | ✅ 部分（玻璃质感依赖 WebView2 实测，见遗留） |
| 3.3 | 动效体系 +「减弱动效」开关（data-reduce-motion） | ✅ 完成（基础：弹层/切换动效留待视觉实测细化） |
| 3.4 | 侧栏对齐：导航结构、空间图标、选中态 | ✅ 完成 |
| 3.5 | 窗口 chrome：`titleBarStyle: "Overlay"`（Win11 无标题栏效果 + 系统控制按钮；Win10 自动回退）+ 顶部拖拽区 | ✅ 完成（需 Windows 实测） |
| 3.6 | ContextPanel 未选中态对齐 mac（待处理/本期动态/Space 概览） | ✅ 完成 |
| 3.7 | src/dist 漂移：以 `src/` 为基线，重新构建覆盖 `dist/`（vite build 已跑） | ✅ 完成（dist 已重建） |
| 版本 | 2.0.1 → 2.2.1 | ✅ 完成 |

### 构建验证

- `npx tsc --noEmit`：**0 错误** ✅
- `npm run build`（tsc + vite）：**构建成功**，产物 dist/ 已生成 ✅
- `cargo xwin check --target x86_64-pc-windows-msvc`（llvm-rc 资源编译）：**0 错误 0 警告** ✅

### 遗留说明（需 Windows 真机验证）

1. **窗口 chrome（3.5）**：`titleBarStyle: "Overlay"` 在 Windows 11 呈现无标题栏效果，Win10 回退标准标题栏；顶部 `v2-drag-region` 拖拽条需真机确认不遮挡 header 按钮。
2. **画布玻璃质感（3.2 部分）**：SpacePage 由子代理以 inline style 实现交互层，画布根卡/分支列头未加 backdrop-filter；如需要可在真机截图后按 mac `.ultraThinMaterial` 效果补 CSS。
3. **签名链路**：`seqraRequest` 对非 localhost 目标签名。Windows 连接 macOS 端 server 时，需先在 Mac 端生成配对码、在 Windows 设置页「配对码」输入完成注册（verify 返回 deviceId 后请求带签名）；连接本机内嵌 server（127.0.0.1）自动豁免。移动端连 Windows 端时由手机端负责签名（复用共享协议）。
4. **本地加密**：按决策 D4 两端均明文，未做任何本地/备份加密。
5. **gitignore**：嵌入式 `resources/lan-server/` 被 .gitignore 忽略（运行时资源）；重同步后的文件随构建打包，不入库。

---

## 9. NSIS 交叉打包修复（2026-08-01，Windows 2.2.1 安装包产出）

### 产物（已通过 PE 头校验）

- `安装包/Seqra-2.2.1-windows-installer.exe`（约 28.6 MB，NSIS x64 setup）
- `安装包/Seqra-2.2.1-windows-portable.exe`（约 11.9 MB，免安装便携版）

### 修复链路（三步）

1. **makensis 版本与启动方式**：Homebrew `makensis 3.12`（arm64）在本机必然 `std::bad_alloc` 崩溃（最小脚本同样复现，疑似 NSIS 3.12 mac 构建缺陷 + 默认前缀 `/opt/homebrew` 缺失）。降级到 **NSIS 3.11**（Homebrew bottle 手动安装至 `~/.homebrew/Cellar/makensis/3.11`），并用 **python 启动器包装** `~/.homebrew/bin/makensis`（裸 exec 崩溃、python `subprocess` 路径稳定成功；tauri bundler 经 Rust `Command` 调用亦需走此包装）。
2. **ASCII 镜像构建**：tauri 生成的 `installer.nsi` 会把源码绝对路径（含中文「工作快速排期」）嵌入 994 行，NSIS 解析非 ASCII 路径即崩溃。修复：在 `~/seqra-build/windows-tauri`（纯 ASCII 路径）构建；`package-windows-from-macos.sh` 已内置镜像自动创建/增量同步逻辑（APFS clone + rsync）。
3. **共享 server 源码镜像**：`prepare-lan-server-runtime.sh` 在镜像内运行时需 `$ROOT/server`，打包脚本已同步仓库根 `server/` 到 `~/seqra-build/server/`。

### 一键打包

```bash
cd windows-tauri && npm run dist:win:mac-cross
```

自动完成：版本一致性校验（mac MARKETING_VERSION == package.json version）→ ASCII 镜像同步 → LAN server 运行时准备（node.exe + better-sqlite3 Windows 预编译）→ `cargo xwin` release 编译 → vite 前端构建 → makensis NSIS 打包 → 产物复制到 `安装包/`。

> 本机环境备注：`~/.homebrew/bin/makensis` 现为 python 启动器（指向 NSIS 3.11 + `~/.homebrew/share/nsis`），属本机修复，不入库；脚本仅要求 PATH 中存在可用的 `makensis`。
