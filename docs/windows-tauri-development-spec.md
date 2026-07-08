# Seqra Windows Tauri 开发约束文档

> **定位**：Windows Tauri 端后续开发的**对齐基准**。每轮开发前必读。
> **原则**：Windows 端允许使用 Web/Tauri 技术实现，但布局、入口、功能语义、按钮位置必须优先对齐 Mac 端（`native-mac/`）。

---

## 0. 相关资料索引

| 文档/目录 | 主题 | 与 Windows Tauri 的关系 | 使用方式 |
|---|---|---|---|
| `handoff.md` | 全端 Phase 历史 | 了解 Mac 功能演进、Linux/Windows 部署 | 查阅 Mac 已有功能清单 |
| `CHANGELOG.md` | 版本变更日志 | 追踪 Mac 1.0→1.5.1 功能演进 | 确认 Windows 落后哪些版本 |
| `README.md` | 项目总览 | 产品定位与技术栈 | 了解品牌、架构 |
| `docs/backup-restore.md` | 备份恢复 UI 计划 | Windows SQLite 需类似方案 | 参考备份策略设计 |
| `docs/SYNC_DESIGN.md` | LAN 同步设计 | Windows 未来同步需遵循同样协议 | 字段映射、冲突规则、soft-delete |
| `docs/server-security.md` | LAN Server 安全 | Windows Server 部署需遵循 token 鉴权、防火墙 | 鉴权规范、不暴露公网 |
| `docs/android-lan-sync-test.md` | Android 同步测试 | 客户端通用规则（拉取失败保留本地） | 同步故障恢复策略 |
| `docs/legacy-electron-and-widget.md` | 历史归档 | 字段映射验证（note↔description 等） | 历史参考，不约束当前 |
| `docs/gpt-android-multiplatform-context.md` | 多端约束 | 硬约束：无云、无账号、无 WebView | 跨平台通用规则 |
| `docs/design/` | 设计预览 | Flat glass 视觉方向 | 视觉风格参考 |
| `docs/ai/CURRENT_STATE.md` | 全端状态 + ADR | ADR-010：Windows 暂缓，激活后采用所有 ADR | 架构决策权威来源 |
| `docs/ai/DECISIONS.md` | 14 条 ADR | ADR-001 SQLite、ADR-004 yyyy-MM-dd、ADR-008 flat glass | 必须遵守 |
| `docs/ai/KNOWN_ISSUES.md` | 跨平台风险 | 日期漂移、不覆盖 note_color/sort_order | 前瞻性防护 |
| `native-mac/` | Mac 主线代码 | **Windows 对齐的权威参考** | 查布局、查按钮、查行为 |
| `ios/` | iOS 代码 | 功能语义参考 | 确认跨平台命名一致性 |
| `windows-tauri/` | Windows 当前实现 | 本轮改造对象 | 对比差距 |

---

## 1. 文档目的

- 这不是普通开发日志，是 Windows Tauri 端后续开发的**对齐基准**
- 目标是让 Windows 端**逐步追平 Mac 主线**，而不是重新设计一个新产品
- Windows 端允许使用 Web/Tauri 技术实现，但布局、入口、功能语义、按钮位置必须**优先对齐 Mac 端**
- 后续每轮 Windows 开发都必须：先查本文档 → 再查 Mac 对应实现 → 再写代码
- 对于同步、备份、设计系统等，已有 `docs/` 文档的，本文档建立引用，不重新发明

---

## 2. 产品定位约束

- **产品名**：序格（中文）/ Seqra（英文）
- Windows 端**禁止**显示 "Windows Tauri 版" 这类开发态描述
- UI 应该看起来像正式客户端，不是技术预览版
- Windows 端**禁止**重新设计一套和 Mac 主线无关的产品结构
- 主界面**不得**被"备份 / 数据工具"占据——底盘区就是排期工作台
- 今日任务、任务总结、Canvas、同步等功能即使未实现，也要按照 Mac 端结构占位，不得随意另放
- 未实现功能必须有明确 toast 或 disabled 状态，不能做无效按钮
- `docs/ai/DECISIONS.md` 的 14 条 ADR 全部适用于 Windows（重点：ADR-001 SQLite、ADR-004 yyyy-MM-dd、ADR-008 flat glass）

---

## 3. 主界面总体布局规范

| 区域 | Mac 端表现 | Windows 应如何实现 | 当前 Windows 状态 | 后续要求 |
|---|---|---|---|---|
| **左侧栏** | NavigationSplitView sidebar（260-320px），8 个分区 | 固定宽度侧边栏（260px），CSS grid | ✅ 已实现 8 分区 | 保持顺序不变 |
| **顶部主工具栏** | 内嵌在工作区标题栏，排序弹窗+密度+新建 | workspace-header 区域 | ⚠️ 缺排序控件 | 添加排序入口 |
| **日期快捷条** | 7 天横条 + 选中高亮 | week-strip 7 按钮 | ✅ 已实现 | 保持 |
| **统计总结区** | 指标卡片 + NL 总结 | summary-bar | ✅ 已实现 | 保持 |
| **任务卡片网格** | CSS-style grid，auto-fill | task-grid | ✅ 已实现 | 保持双密度 |
| **右下角 FAB** | 固定圆形按钮 | floating-add | ✅ 已实现 | 保持 |
| **Toast/Modal 层** | SwiftUI sheet/popover | 固定定位 div | ✅ 已实现 | 保持 |

**特别说明**：
- 主界面首先是排期工作台，不是设置中心
- 数据导入导出、备份、同步配置不应占据主内容区
- Windows 不得把工具性功能提升为主功能区

---

## 4. 左侧栏结构规范

左侧栏顺序**固定**，不允许随意调整：

| 分区 | 按钮/入口 | Mac 行为 | Windows 当前行为 | 后续约束 |
|---|---|---|---|---|
| 1. 品牌区 | 图标 + "序格" | SidebarIcon 38×38 + 品牌名 | "序"字 CSS mark + "序格" ✅ | 禁止显示"Windows Tauri 版" |
| 2. 周期视图 | 周/月/季度/全览 | SlidingSelectionBackground 胶囊滑块 | segmented 按钮组 ⚠️ 缺滑动动画 | 后续加胶囊动画 |
| 3. 日历周期 | ← 今天 → | 左右箭头+回到今天 | ✅ 已实现 | "回到今天"改"今天" |
| 4. 快速查看 | 当前/过往/已完成/回收站 | 4 图标按钮 | ✅ 已实现 | 保持 |
| 5. 工作辅助 | 今日任务 | 点击进入 DailyBoardView | ⚠️ disabled 占位 | toast: "今日任务功能将在后续版本同步" |
| 5. 工作辅助 | 任务总结 | 点击进入 SummaryView | ⚠️ disabled 占位 | toast: "任务总结功能将在后续版本同步" |
| 6. 搜索 | 搜索框 | TextField + 搜索图标 | ✅ 已实现 | 保持 |
| 7. 模块 | 全部+模块列表+数量+新增 | Popover 新增/重命名/删除 | ✅ Modal 实现 | 编辑/删除图标 hover 时显示 |
| 8. 个人数据 | 导出/导入/备份/备份列表 | 图标按钮 | ✅ 已实现 | 备份列表可后续移到设置页 |

**特别说明**：
- "今日任务 / 任务总结"即使暂未实现，也必须占据工作辅助位置
- "个人数据"只能放低频数据操作——备份列表如存在应弱化
- 不允许把导入/导出/备份放到顶部主工具栏

---

## 5. 顶部工具栏规范

| 顶部控件 | Mac 行为 | Windows 当前状态 | 点击/展开内容 | 后续约束 |
|---|---|---|---|---|
| 标题 | "本周工作"/"月工作" 等 | ✅ 已实现 | — | 保持 |
| 周日期条 | 7 天按钮，点击选中某天 | ✅ 已实现 | 选中日期作为筛选 | 保持 |
| 排序字段 | 弹出选择 7 种排序 | ❌ 未实现 | toast: "排序功能将在后续版本同步" | 后续对接现有 order 字段 |
| 排序方向 | 正序/倒序切换 | ❌ 未实现 | toast（同排序） | 后续一起实现 |
| 速览/默认 | 双密度切换 | ✅ 已实现（紧凑化后） | 切换 task-grid class | 保持 |
| 夜间模式 | 三档（跟随系统/浅色/深色） | ⚠️ disabled 占位 | toast: "夜间模式将在后续版本同步" | 后续对接 SeqraTheme |
| 指定日期 | 日期选择器 | ✅ 已实现（已紧凑化） | 日期 input | 保持 |

**特别说明**：
- 如果排序尚未完整实现，不得只做无效按钮——toast 提示即可
- 夜间模式未实现时不得切换半成品主题
- 顶部工具栏应紧凑，不得做成粗大的按钮堆

---

## 6. 任务卡片结构规范

TaskCard **固定结构**（Mac 对齐）：

| 层级 | 必须元素 | 交互 | Windows 当前状态 | 后续要求 |
|---|---|---|---|---|
| 1. 容器 | 优先级色条（左 6px）+ 便签色背景 | 拖拽排序 | ✅ 已实现 | 保持 |
| 2. Header | 任务名称 + 时间区间 | 右键编辑 | ✅ 已实现 | 标题和字段不可混在一起 |
| 3. Meta grid | 2×2：模块/负责人/状态/颜色 | 内联 select/input 编辑 | ✅ 已实现 | 每个字段有 label |
| 4. 便签 | label "便签" + textarea | onBlur 保存 + Ctrl+Enter | ✅ 已实现 | 空显示 placeholder "暂无便签" |
| 5. Hover rail | 编辑/删除/上移/下移 | 默认隐藏，hover 显示 | ✅ 已实现 | 位置在卡片右侧靠上 |
| 6. 回收站 | 简化视图：恢复 + 彻底删除 | 右键恢复 | ✅ 已实现 | 保留恢复和永久删除 |

**禁止事项**：
- 禁止把任务卡片做成单行列表
- 禁止把编辑/删除按钮放成底部大按钮
- 禁止隐藏模块/负责人/状态/颜色四字段
- 禁止便签只读
- 禁止为了节省空间取消时间区间
- 禁止卡片宽度过大导致只剩一两列
- 禁止卡片过度粗大、过度留白
- 禁止让速览模式完全丢失核心字段（模块/负责人/状态）

---

## 7. 弹窗、Modal、Popover 规范

| 弹窗/Popover | 入口 | 内容 | Mac 行为 | Windows 当前状态 | 约束 |
|---|---|---|---|---|---|
| 新增任务 | FAB + / 右键编辑 | TaskDialog（标题/日期/字段/颜色/便签） | Sheet | ✅ Modal form | 保持 |
| 编辑任务 | 卡片编辑按钮 / 右键 | TaskDialog | Sheet | ✅ Modal form | 保持 |
| 新增模块 | 模块区 + 按钮 | Modal → 输入名称 | Popover | ✅ Modal form | 禁止 window.prompt |
| 重命名模块 | 模块编辑图标 | Modal → 输入新名称 | Popover | ✅ Modal form | 禁止 window.prompt |
| 删除模块确认 | 模块删除图标 | Modal → 二次确认 | Alert | ✅ Modal confirm | 禁止 window.confirm |
| 导入 JSON | 个人数据 → 导入 | 系统文件选择 + 确认 | NSOpenPanel | ⚠️ html file input | 后续改用 Tauri dialog |
| 导出 JSON | 个人数据 → 导出 | 保存位置选择 | NSSavePanel | ⚠️ Blob download | 后续改用 Tauri dialog |
| 创建备份 | 个人数据 → 备份 | 调用 Rust command + toast | 设置页按钮 | ✅ 已实现 | 后续移到设置页 |
| 备份列表 | 个人数据 → 备份列表 | Modal → 文件名+大小列表 | 设置页 | ✅ Modal list | 后续移到设置页 |
| 设置页 | （暂无入口） | 独立窗口 Cmd+, | Settings Window | ❌ 未实现 | 后续新建 Settings 视图 |
| 今日任务 | 工作辅助区 | 每日看板视图 | DailyBoardView | ❌ 未实现 | 后续实现，入口已占位 |

**特别说明**：
- 模块新增/重命名**禁止**再使用 window.prompt
- 删除确认**禁止**再使用 window.confirm
- 导入/导出应优先使用系统文件选择体验（后续接 Tauri dialog plugin）
- 备份恢复不应在主界面变成大功能区——后续更适合进入设置页

---

## 8. 功能按钮与展开内容清单

| 按钮/入口 | 所在区域 | 点击行为 | 展开内容 | 当前是否实装 | 未实装处理 |
|---|---|---|---|---|---|
| 周 | 周期视图 | 切换为周视图 | 筛选本周任务 | ✅ | — |
| 月 | 周期视图 | 切换为月视图 | 筛选本月任务 | ✅ | — |
| 季度 | 周期视图 | 切换为季度视图 | 筛选本季度任务 | ✅ | — |
| 全览 | 周期视图 | 切换为全览视图 | 显示所有任务 | ✅ | — |
| ← | 日历周期 | 切换到上一周期 | 更新 selectedDate | ✅ | — |
| 今天 | 日历周期 | 回到当前周期 | selectedDate = todayString() | ✅ | — |
| → | 日历周期 | 切换到下一周期 | 更新 selectedDate | ✅ | — |
| 当前周期 | 快速查看 | 筛选未完成且未删除 | filterQuickView | ✅ | — |
| 过往任务 | 快速查看 | 筛选已过截止日 | filterQuickView | ✅ | — |
| 已完成 | 快速查看 | 筛选已完成 | filterQuickView | ✅ | — |
| 回收站 | 快速查看 | 筛选已删除 | filterQuickView | ✅ | — |
| 今日任务 | 工作辅助 | 进入今日任务看板 | 暂未实现 | ❌ | toast: "今日任务功能将在后续版本同步" |
| 任务总结 | 工作辅助 | 进入任务总结 | 暂未实现 | ❌ | toast: "任务总结功能将在后续版本同步" |
| 搜索框 | 搜索 | 输入即搜索 | 过滤 visibleTasks | ✅ | — |
| 新增模块 | 模块区 | Modal form → 输入名称 | 保存到 modules | ✅ | — |
| 编辑模块（图标） | 模块行 | Modal → 重命名 | 级联更新任务 | ✅ | — |
| 删除模块（图标） | 模块行 | Modal → 二次确认 → 删除 | 任务移至"其他" | ✅ | — |
| 全部（模块） | 模块区 | 显示所有模块任务 | selectedModule = "全部" | ✅ | — |
| 单个模块 | 模块区 | 筛选该模块任务 | selectedModule = name | ✅ | — |
| 排序字段 | 顶部工具栏 | 选择排序方式 | 暂未实现 | ❌ | toast: "排序功能将在后续版本同步" |
| 排序方向 | 顶部工具栏 | 切换正序/倒序 | 暂未实现 | ❌ | toast（同上） |
| 速览 | 顶部工具栏 | 紧凑卡片密度 | density = "overview" | ✅ | — |
| 默认 | 顶部工具栏 | 完整卡片密度 | density = "default" | ✅ | — |
| 夜间模式 | 顶部工具栏 | 切换主题 | 暂未实现 | ❌ | toast: "夜间模式将在后续版本同步" |
| 指定日期 | 顶部工具栏 | 选择日期 | 日期 input | ✅ | — |
| FAB + | 右下角 | 打开新增任务 Modal | TaskDialog | ✅ | — |
| 卡片编辑 | hover rail / 右键 | 打开编辑任务 Modal | TaskDialog | ✅ | — |
| 卡片删除 | hover rail | 软删除（移入回收站） | softDeleteTask | ✅ | toast: "任务已移入回收站" |
| 上移 | hover rail | 与上方任务交换 order | moveTask(-1) | ✅ | — |
| 下移 | hover rail | 与下方任务交换 order | moveTask(1) | ✅ | — |
| 便签编辑 | 卡片便签区 | 内联编辑 → onBlur 保存 | updateTask | ✅ | — |
| 导入 | 个人数据 | 选择 JSON 文件 → 导入 | import_planner_json | ✅ | — |
| 导出 | 个人数据 | 导出 JSON → 浏览器下载 | export_planner_json | ⚠️ 无保存位置选择 | 后续接 Tauri dialog |
| 备份 | 个人数据 | 创建 SQLite 备份 | create_manual_backup | ✅ | 后续移到设置页 |
| 备份列表 | 个人数据 | 查看备份文件列表 | list_backups | ✅ | 后续移到设置页 |
| 设置入口 | （暂无） | 打开设置页 | 暂未实现 | ❌ | 后续新建，建议 Cmd+, 或侧栏底部 |

---

## 9. 已实现 / 未实现 / 暂缓功能清单

### P0 — Windows 本地版基本使用必需

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| 任务 CRUD | ✅ | ✅ | — |
| 日期切换（周/月/季度/全览） | ✅ | ✅ | — |
| 模块筛选 | ✅ | ✅ | — |
| 数据持久化（SQLite） | ✅ | ✅ | — |
| JSON 导入导出 | ✅ | ⚠️ 缺保存位置选择 | 接 Tauri dialog plugin |
| SQLite 备份（创建） | ✅ | ✅ | 后续移到设置页 |
| 错误提示（Toast） | ✅ | ✅ | — |
| 空状态引导 | ✅ | ✅ | — |

### P1 — 影响日常体验和 Mac 对齐

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| 任务卡片完整结构 | ✅ | ✅（本轮已对齐） | 持续微调 |
| 排序控件 | ✅ | ❌ | 加排序 popover，对接 order 字段 |
| 设置页框架 | ✅（独立 Window） | ❌ | 新建 Settings 视图 |
| 今日任务入口 | ✅ | ⚠️ 占位 | toast 提示，位置已正确 |
| 任务总结入口 | ✅ | ⚠️ 占位 | toast 提示，位置已正确 |
| 顶部工具栏对齐 | ✅ | ⚠️ 缺排序 | 加排序入口 |
| JSON 导出保存位置 | ✅ | ❌（Blob 下载） | 接 Tauri dialog |

### P2 — 主线功能追平

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| 每日看板（今日任务） | ✅ | ❌ | 阶段 C 移植 |
| 周总结（任务总结） | ✅ | ❌ | 阶段 C 移植 |
| 深色模式 | ✅（完整色板） | ❌ | 阶段 B 实现 |
| Flat Glass 胶囊控件 | ✅ | ❌ | 阶段 B CSS 改造 |
| 内联编辑完整体验 | ✅ | ⚠️（select/input 可用但粗糙） | 后续美化 |
| 回收站 UI | ✅ | ⚠️（简化版可用） | 后续美化 |

### P3 — 高级功能

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| Task Canvas | ✅ | ❌ | 阶段 D |
| LAN 同步（服务端+客户端） | ✅（Mac 服务端） | ❌ | 阶段 E |
| 备份恢复 UI | ✅ | ❌（仅备份创建） | 阶段 D |
| 通知提醒 | ❌（Mac 无） | ❌ | 阶段 D |
| 开机自启动 | ✅ | ❌ | 后续 |

---

## 10. 数据能力与 UI 对应关系

| Rust command | 数据能力 | 当前 UI 入口 | 问题 | 后续要求 |
|---|---|---|---|---|
| `load_planner_data` | 读取所有任务+模块 | App 初始化 useEffect | ✅ 正常 | — |
| `save_planner_data` | 全量写入 | commit() → 所有操作 | ✅ 正常 | — |
| `export_planner_json` | 导出 JSON 字符串 | 个人数据 → 导出按钮 | ⚠️ Blob 下载，用户无法选路径 | 接 Tauri dialog save |
| `import_planner_json` | 导入 JSON 字符串 | 个人数据 → 导入按钮 + html file input | ⚠️ 非原生文件选择 | 接 Tauri dialog open |
| `create_manual_backup` | VACUUM INTO 备份 | 个人数据 → 备份按钮 | ⚠️ 入口位置合理但后续应移到设置页 | 当前保留，后续移到设置页 |
| `list_backups` | 读取备份文件列表 | 个人数据 → 备份列表按钮 → Modal | ⚠️ 同上 | 当前保留，后续移到设置页 |
| `sync_state` 表 | 同步元数据（schema 已有） | ❌ 无 UI | — | 阶段 E 启用 |

**特别说明**：
- 不要把备份列表作为主界面重点能力
- JSON 导出当前不能选择保存位置，标为待优化
- `sync_state`、`projects`、`users` 表 schema 已就绪但前端完全未使用

---

## 11. Windows 开发禁止事项

1. 禁止基于旧分支 `feature/windows-tauri-app` 开发
2. 禁止将 `cargo xwin build` 裸 exe 当作正式产物（必须用 `tauri build`）
3. 禁止在正式版本显示 "Windows Tauri 版"
4. 禁止随意改变左侧栏 8 分区顺序
5. 禁止把备份/导入导出放成主功能区
6. 禁止做只有 Windows 有、Mac 没有的主界面结构
7. 禁止引入大型 UI 框架（如 MUI, Ant Design）
8. 禁止未确认就改数据库 schema
9. 禁止在未稳定本地体验前做 LAN 同步
10. 禁止在卡片底部铺满编辑/删除按钮
11. 禁止无效按钮无 toast 提示
12. 禁止 `console.error` 替代用户可见错误提示
13. 禁止 `toISOString().slice(0, 10)` 生成本地日期
14. 禁止跳过 `npm run build` 直接 `cargo xwin build`
15. 禁止把"备份列表"做成主界面重点功能
16. 禁止为了快速实现而破坏 Mac 端信息结构
17. 禁止在同步/iOS 收尾工作中顺手改 Windows Tauri（ADR-010）
18. 禁止覆盖 `note_color`/`sort_order` 等 desktop-only 字段（`docs/SYNC_DESIGN.md`）
19. 禁止使用 ISO timestamp 替代 `yyyy-MM-dd` 日期格式（ADR-004）
20. 禁止将 `server/data` 打进交付包（`docs/ai/KNOWN_ISSUES.md`）

---

## 12. 后续开发流程约束

每轮 Windows 开发必须遵循：

1. **先查本文档** — 确认要改的功能在哪个章节有约束
2. **再查 Mac 对应实现** — `native-mac/` 中找对应 Swift 文件
3. **再查 Windows 当前实现** — `windows-tauri/src/` 中找对应 TSX 文件
4. **先做最小改动** — 一轮只做一个方向（布局/卡片/工具/功能）
5. **不跨阶段开发** — 当前在阶段 A，不要跳到阶段 C
6. **不改 Mac/iOS 代码** — 除非明确要求
7. **每轮必须执行**：
   - `tsc --noEmit`（零错误）
   - `vite build`（成功）
   - `cargo check`（成功）
   - `npm run dist:win:mac-cross`（成功产出 exe）
8. **每轮输出**：
   - 当前分支和最新 commit
   - 修改文件清单
   - 对齐了本文档哪一章
   - 是否偏离 Mac
   - 是否有未实装按钮
   - 是否有新增占位
   - 构建结果（tsc/vite/cargo/tauri build）
   - 新 exe 路径
9. **实机反馈回来后再进入下一轮**

---

## 13. 下一阶段建议

| 推荐顺序 | 下一轮任务 | 原因 | 涉及文件 | 风险 | 验收标准 |
|---|---|---|---|---|---|
| **1（最优先）** | JSON 导出接 Tauri dialog plugin | 用户反馈无保存位置，体验差 | package.json, Cargo.toml, lib.rs, App.tsx, capabilities/ | 中：需改 Rust 注册 plugin | 导出弹出系统保存对话框，可选路径 |
| **2** | 排序控件 | 影响日常使用，核心字段 | App.tsx, styles.css | 低：纯前端 | 7 种排序 + 正倒序可用 |
| **3** | 设置页框架 | 统一收纳备份/导入导出/关于 | App.tsx（新增 Settings 视图）, styles.css | 中：新增视图 | 独立设置视图，Cmd+, 打开 |
| **4** | 深色模式基础 | 视觉对齐的重要一步 | styles.css, App.tsx | 中：需测所有组件 | 跟随系统/浅色/深色三档 |
| **5** | 今日任务（每日看板） | Mac 1.5.x 核心功能 | 新建 DailyBoard.tsx, Rust 扩展 | 高：需 Rust + 前端 | 日期切换 + 任务添加/移除 |

[goal:continue]
