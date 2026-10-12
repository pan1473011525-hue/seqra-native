# Seqra Windows Tauri 开发约束文档

> **定位**：Windows Tauri 端后续开发的**对齐基准**。每轮开发前必读。
> **原则**：Windows 端允许使用 Web/Tauri 技术实现，但布局、入口、功能语义、按钮位置必须优先对齐 Mac 端（`native-mac/`）。

---

## 2026-10-12 补充：2.8.1 交互对齐

本轮用户明确要求同步 Mac 2.8.1 五项交互，以当前 `native-mac/` 实现为准：日期文字回今天、图标选日；详情右上角弱化完成任务，右下角“完成编辑”；备注双击原位编辑；详情同容器纵向展开编辑；画布显示已完成开关不影响统计与列表。该规则优先于下文旧版本关于便签常态可编辑、编辑任务独立弹窗的描述。Windows 开发分支继续独立，不随 Mac 交互合入主线。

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
| **顶部主工具栏** | 内嵌在工作区标题栏，排序弹窗+密度+日期选择 | workspace-header 区域 | ✅ 已实现 | 保持紧凑 |
| **日期快捷条** | 7 天横条 + 选中高亮 | week-strip 7 按钮 | ✅ 已实现 | 仅"周 + 当前周期"显示 |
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
| 1. 品牌区 | 图标 + "序格" | 新版白底 AppIcon + 品牌名 | ✅ 已改为正式图标 | 禁止 CSS 文字图标、禁止老版本图标 |
| 2. 周期视图 | 周/月/季度/全览 | SlidingSelectionBackground 胶囊滑块 | segmented 按钮组 ⚠️ 缺滑动动画 | 后续加胶囊动画 |
| 3. 日历周期 | ← 今天 → | 左右箭头+回到今天 | ✅ 已实现 | "回到今天"改"今天" |
| 4. 快速查看 | 当前周期/未完成/已完成 | 3 图标按钮 | ✅ 已实机确认 | 回收站不在快速查看区 |
| 5. 工作辅助 | 今日任务 | 点击进入 DailyBoardView | ⚠️ disabled 占位 | toast: "今日任务功能将在后续版本同步" |
| 5. 工作辅助 | 任务总结 | 点击进入 SummaryView | ⚠️ disabled 占位 | toast: "任务总结功能将在后续版本同步" |
| 6. 搜索 | 搜索框 | TextField + 搜索图标 | ✅ 已实现 | 保持 |
| 7. 模块 | 全部+模块列表+数量+新增 | 右键模块弹出编辑/删除 popover | ✅ 已实机确认 | 默认只显示名称和数量；"全部"右键无反应 |
| 8. 个人数据 | 回收站/设置 | 贴近左侧栏底部的低频入口 | ✅ 已实机确认 | 导入/导出在设置页"数据"；备份在设置页"备份" |

**特别说明**：
- "今日任务 / 任务总结"即使暂未实现，也必须占据工作辅助位置
- "个人数据"只能放低频数据操作，当前主界面只放回收站、设置
- 导入/导出只在设置页"数据"分类中操作
- 创建备份、备份列表只在设置页"备份"分类中操作
- 不允许把导入/导出/备份放到顶部主工具栏或主界面个人数据区
- 模块行默认保持干净：左键筛选，右键具体模块才出现编辑/删除 popover，右键"全部"必须 preventDefault 且无反应

---

## 5. 顶部工具栏规范

| 顶部控件 | Mac 行为 | Windows 当前状态 | 点击/展开内容 | 后续约束 |
|---|---|---|---|---|
| 标题 | 随当前周期/快速查看变化 | ✅ 已实机确认 | — | 周/月/季度/全览为本周/本月/本季度/全部工作；未完成/已完成/回收站显示各自标题 |
| 周日期条 | 本周工作时 7 天按钮 | ✅ 已实机确认 | 选中日期作为筛选 | 仅"周 + 当前周期"显示；月/季度/全览/未完成/已完成/回收站隐藏 |
| 排序字段 | 弹出选择 7 种排序 | ✅ 已实现 | 选择排序字段 | 保持紧凑 popover，不提升为主功能区 |
| 排序方向 | 正序/倒序切换 | ✅ 已实现 | 切换升序/降序 | 非默认排序下手动排序应给出提示 |
| 速览/默认 | 双密度切换 | ✅ 已实机确认 | 切换 task-grid class | 首次打开默认"默认"全尺寸卡片；速览可手动切换 |
| 夜间模式 | 三档（跟随系统/浅色/深色） | ⚠️ disabled 占位 | toast: "夜间模式将在后续版本同步" | 后续对接 SeqraTheme |
| 指定日期 | 日期选择器 | ✅ 已实机确认 | 日期 input | 日历图标和文字横向排列，不允许竖向挤压 |

**特别说明**：
- 排序控件已进入顶部工具栏，但不得挤压标题、周日期条和日期选择器
- 夜间模式未实现时不得切换半成品主题
- 顶部工具栏应紧凑，不得做成粗大的按钮堆
- 顶部标题不能硬编码为"本周工作"，必须从 `viewMode` + `quickView` 派生
- 周日期条只是周视图当前周期的快捷选择，不是所有视图的固定装饰

---

## 6. 任务卡片结构规范

TaskCard **固定结构**（Mac 对齐）：

| 层级 | 必须元素 | 交互 | Windows 当前状态 | 后续要求 |
|---|---|---|---|---|
| 1. 容器 | 优先级色条（左 6px）+ 便签色背景 | 拖拽排序 | ✅ 已实现 | 保持 |
| 2. Header | 任务名称 + 时间区间 | 右键编辑 | ✅ 已实现 | 标题和字段不可混在一起 |
| 3. Meta grid | 2×2：模块/负责人/状态/颜色 | 内联 select/input 编辑 | ✅ 已实现 | 每个字段有 label |
| 4. 便签 | label "便签" + textarea | onBlur 保存 + Ctrl+Enter | ✅ 已实现 | 空显示 placeholder "暂无便签" |
| 5. Hover rail | 编辑/删除 | 默认隐藏，hover 显示，横向排列 | ✅ 已实机确认 | 不显示上移/下移箭头；moveTask 可保留但不作为 hover 主 UI |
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
- 禁止速览模式三个核心信息块右侧明显留白，必须三等分铺满一行
- 禁止把上移/下移箭头重新放回卡片 hover 操作条

---

## 7. 弹窗、Modal、Popover 规范

| 弹窗/Popover | 入口 | 内容 | Mac 行为 | Windows 当前状态 | 约束 |
|---|---|---|---|---|---|
| 新增任务 | FAB + / 右键编辑 | TaskDialog（标题/日期/字段/颜色/便签） | Sheet | ✅ Modal form | 保持 |
| 编辑任务 | 卡片编辑按钮 / 右键 | TaskDialog | Sheet | ✅ Modal form | 保持 |
| 新增模块 | 模块区 + 按钮 | Modal → 输入名称 | Popover | ✅ Modal form | 禁止 window.prompt |
| 重命名模块 | 模块编辑图标 | Modal → 输入新名称 | Popover | ✅ Modal form | 禁止 window.prompt |
| 删除模块确认 | 模块删除图标 | Modal → 二次确认 | Alert | ✅ Modal confirm | 禁止 window.confirm |
| 导入 JSON | 设置页 → 数据 → 导入 JSON | 系统文件选择 + 确认 | NSOpenPanel | ✅ Tauri dialog | 保持在设置页数据分类 |
| 导出 JSON | 设置页 → 数据 → 导出 JSON | 保存位置选择 | NSSavePanel | ✅ Tauri dialog | 保持在设置页数据分类 |
| 创建备份 | 设置页 → 备份 | 调用 Rust command + toast | 设置页按钮 | ✅ 数据能力已有 | 主界面不放入口 |
| 备份列表 | 设置页 → 备份 | 设置页内容区显示备份文件 | 设置页 | ✅ 数据能力已有 | 主界面不放入口 |
| 设置页 | （暂无入口） | 独立窗口 Cmd+, | Settings Window | ❌ 未实现 | 后续新建 Settings 视图 |
| 今日任务 | 工作辅助区 | 每日看板视图 | DailyBoardView | ❌ 未实现 | 后续实现，入口已占位 |

**特别说明**：
- 模块新增/重命名**禁止**再使用 window.prompt
- 删除确认**禁止**再使用 window.confirm
- 导入/导出应优先使用系统文件选择体验（后续接 Tauri dialog plugin）
- 备份恢复不应在主界面变成大功能区——后续更适合进入设置页
- Tauri 正式界面不应暴露浏览器默认右键菜单；自定义右键区域用项目内 popover，其他区域 preventDefault 或无反应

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
| 未完成 | 快速查看 | 筛选未删除且状态不是已完成的任务 | filterQuickView | ✅ | 不限制是否过期；不显示周日期条 |
| 已完成 | 快速查看 | 筛选已完成 | filterQuickView | ✅ | — |
| 回收站 | 个人数据 | 筛选已删除 | filterQuickView | ✅ | 主界面入口在个人数据区，不在快速查看区 |
| 今日任务 | 工作辅助 | 进入今日任务看板 | 暂未实现 | ❌ | toast: "今日任务功能将在后续版本同步" |
| 任务总结 | 工作辅助 | 进入任务总结 | 暂未实现 | ❌ | toast: "任务总结功能将在后续版本同步" |
| 搜索框 | 搜索 | 输入即搜索 | 过滤 visibleTasks | ✅ | — |
| 新增模块 | 模块区 | Modal form → 输入名称 | 保存到 modules | ✅ | — |
| 编辑模块（右键 popover） | 模块行 | Modal → 重命名 | 级联更新任务 | ✅ | 默认不常显编辑按钮 |
| 删除模块（右键 popover） | 模块行 | Modal → 二次确认 → 删除 | 任务移至"其他" | ✅ | 默认不常显删除按钮 |
| 全部（模块） | 模块区 | 显示所有模块任务 | selectedModule = "全部" | ✅ | 右键无反应且不显示浏览器菜单 |
| 单个模块 | 模块区 | 左键筛选；右键编辑/删除 | selectedModule = name / popover | ✅ | 模块数量胶囊保持 |
| 排序字段 | 顶部工具栏 | 选择排序方式 | 排序 popover | ✅ | 7 种排序字段 |
| 排序方向 | 顶部工具栏 | 切换正序/倒序 | 升序/降序按钮 | ✅ | 非默认排序下限制手动调整顺序 |
| 速览 | 顶部工具栏 | 紧凑卡片密度 | density = "overview" | ✅ | 非首次默认，可手动切换 |
| 默认 | 顶部工具栏 | 完整卡片密度 | density = "default" | ✅ | 首次打开默认选中 |
| 夜间模式 | 顶部工具栏 | 切换主题 | 暂未实现 | ❌ | toast: "夜间模式将在后续版本同步" |
| 指定日期 | 顶部工具栏 | 选择日期 | 日期 input | ✅ | — |
| FAB + | 右下角 | 打开新增任务 Modal | TaskDialog，默认日期继承 selectedDate | ✅ | 保存失败必须 toast 明确提示 |
| 卡片编辑 | hover rail / 右键 | 打开编辑任务 Modal | TaskDialog | ✅ | — |
| 卡片删除 | hover rail | 软删除（移入回收站） | softDeleteTask | ✅ | toast: "任务已移入回收站" |
| 上移 | 非 hover 主 UI（如后续另设入口） | 与上方任务交换 order | moveTask(-1) | ⚠️ 逻辑可保留 | 不显示在卡片 hover 操作条 |
| 下移 | 非 hover 主 UI（如后续另设入口） | 与下方任务交换 order | moveTask(1) | ⚠️ 逻辑可保留 | 不显示在卡片 hover 操作条 |
| 便签编辑 | 卡片便签区 | 内联编辑 → onBlur 保存 | updateTask | ✅ | — |
| 导入 | 设置页 → 数据 | 系统文件选择 → 导入 | import_planner_json_from_file | ✅ | 不放主界面个人数据区 |
| 导出 | 设置页 → 数据 | 系统保存面板 → 导出 | export_planner_json_to_file | ✅ | 不放主界面个人数据区 |
| 备份 | 设置页 → 备份 | 创建 SQLite 备份 | create_manual_backup | ✅ 数据能力已有 | 不放主界面 |
| 备份列表 | 设置页 → 备份 | 查看备份文件列表 | list_backups | ✅ 数据能力已有 | 不放主界面 |
| 设置入口 | 个人数据 | 打开设置页 | SettingsPanel | ✅ | 与回收站平分底栏宽度 |

---

## 9. 已实现 / 未实现 / 暂缓功能清单

### P0 — Windows 本地版基本使用必需

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| 任务 CRUD | ✅ | ✅ | — |
| 日期切换（周/月/季度/全览） | ✅ | ✅ | — |
| 模块筛选 | ✅ | ✅ | — |
| 数据持久化（SQLite） | ✅ | ✅ | — |
| JSON 导入导出 | ✅ | ✅ | 设置页"数据"分类保留导出/导入入口 |
| SQLite 备份（创建） | ✅ | ✅ 数据能力已有 | 主界面不放入口，后续进设置页 |
| 错误提示（Toast） | ✅ | ✅ | — |
| 空状态引导 | ✅ | ✅ | — |
| 主界面回收站/设置入口 | ✅ | ✅ | 位于个人数据区，不在快速查看区 |

### P1 — 影响日常体验和 Mac 对齐

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| 任务卡片完整结构 | ✅ | ✅（本轮已对齐） | 持续微调 |
| 排序控件 | ✅ | ✅ | 持续验证排序和手动排序边界 |
| 设置页框架 | ✅（独立 Window） | ⚠️ Modal/Sheet 框架已完成 | 后续可评估独立窗口 |
| 今日任务入口 | ✅ | ⚠️ 占位 | toast 提示，位置已正确 |
| 任务总结入口 | ✅ | ⚠️ 占位 | toast 提示，位置已正确 |
| 顶部工具栏对齐 | ✅ | ✅ | 标题、周日期条、日期选择器按实机规则保持 |
| 模块右键 popover | ✅ | ✅ | 默认不常显编辑/删除；"全部"右键无反应 |
| 速览卡片三等分 | ✅ | ✅ | 三个核心信息块铺满一行 |

### P2 — 主线功能追平

| 功能 | Mac 状态 | Windows 状态 | 下一步 |
|---|---|---|---|
| 每日看板（今日任务） | ✅ | ❌ | 阶段 C 移植 |
| 周总结（任务总结） | ✅ | ❌ | 阶段 C 移植 |
| 深色模式 | ✅（完整色板） | ❌ | 阶段 B 实现 |
| Flat Glass 胶囊控件 | ✅ | ⚠️ 部分实现 | 后续只做小步微调，避免重画主界面 |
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
| `export_planner_json_to_file` / `export_planner_json` | 导出 JSON | 设置页 → 数据 → 导出 JSON | ✅ 设置页低频入口 | 不放主界面个人数据区，不提升到顶部 |
| `import_planner_json_from_file` / `import_planner_json` | 导入 JSON | 设置页 → 数据 → 导入 JSON | ✅ 设置页低频入口 | 不放主界面个人数据区，不提升到顶部 |
| `create_manual_backup` | VACUUM INTO 备份 | 设置页 → 备份 | ✅ 数据能力已有，主界面不放入口 | 仅创建备份，不做恢复 |
| `list_backups` | 读取备份文件列表 | 设置页 → 备份 | ✅ 数据能力已有，主界面不放入口 | 仅查看列表，不做删除/恢复 |
| `sync_state` 表 | 同步元数据（schema 已有） | ❌ 无 UI | — | 阶段 E 启用 |

**特别说明**：
- 不要把备份列表作为主界面重点能力
- 主界面个人数据区只放回收站、设置；导入/导出在设置页"数据"，备份相关在设置页"备份"
- `sync_state`、`projects`、`users` 表 schema 已就绪但前端完全未使用

## 10.1 Canvas 数据约束

Windows Canvas 必须保持 Mac 语义：它是任务关联的**本地创作画布**，用于图片、文字、灵感草稿和临时排版；不是协作数据，也不是跨设备工作数据。

- 允许：SQLite 本地保存、`canvas-assets/` 本地素材管理、本地 SQLite Backup 恢复。
- 禁止：将 Canvas item 上传 Server、增加 Canvas Sync API、将 Canvas assets 加入 LAN payload、将 Canvas 加入 legacy JSON 导入导出或多端冲突解决。
- 备份用于恢复同一设备；Canvas 图片以本地路径引用，恢复时须保留相应素材目录。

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
21. 禁止把回收站重新放回快速查看区
22. 禁止在模块行常显编辑/删除按钮
23. 禁止右键"全部"模块弹出浏览器默认菜单或模块菜单
24. 禁止在任务卡片 hover 操作条显示上移/下移箭头
25. 禁止让顶部标题长期硬编码为"本周工作"
26. 禁止在月/季度/全览/过往/已完成/回收站显示周日期条
27. 禁止在 Tauri 正式界面暴露浏览器默认右键菜单
28. 禁止使用 CSS 文字图标或旧版图标冒充正式 App 图标
29. 禁止将 Canvas item 或 Canvas assets 加入 Server/LAN payload，或以“跨端对齐”为由设计 Canvas Sync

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

### 已完成

- Task 数据同步、Module metadata、Daily Board placement 与 Task SyncStatus 生命周期已进入 Windows 工作数据协议。
- Canvas 已按 Mac 语义回正为本地文字/图片创作画布。

| 推荐顺序 | 下一轮任务 | 边界 | 验收标准 |
|---|---|---|---|
| **1** | Canvas 本地能力完善 | 只改本地 SQLite/UI/素材管理；不接 Server、LAN、JSON | 图片拖入/缩放、文字编辑、对齐、分组、撤销恢复可用 |
| **2** | JSON v2（如需要） | 不修改 legacy `tasks + modules` | 完整迁移范围和冲突策略独立设计 |
| **3** | 同步冲突 UI | 仅 Task/Module/Daily Board 工作数据 | `conflict` / `failed` 可见且可处理 |
| **4** | Windows 体验细节优化 | 保持第 14 章主界面规则 | 不回退已实机确认 shell 结构 |

---

## 14. 已实机确认的界面规则

以下规则来自 Mac 实机截图对齐和 Windows 实机测试反馈，是后续 Windows 主界面开发的强约束；若与前文旧阶段描述冲突，以本章为准。

1. **快速查看区**：只保留"当前周期 / 未完成 / 已完成"3 个入口；回收站不在快速查看区；未完成显示未删除且状态不是已完成的任务，不限制是否过期。
2. **个人数据区**：位于左侧栏底部并贴近软件底边；当前主界面只保留"回收站 / 设置"2 个低频入口；导入/导出在设置页"数据"，创建备份、备份列表在设置页"备份"。
3. **模块区**：模块行默认只显示模块名和数量胶囊；不常显编辑/删除；右键具体模块出现小型 flat glass popover，内容为编辑/删除；右键"全部"无反应且不显示浏览器默认菜单；左键模块仍用于筛选。
4. **任务卡片 hover 操作**：hover 操作条只保留编辑/删除，横向排列；不显示上移/下移箭头；如保留 `moveTask` 逻辑，也不得作为卡片 hover 主 UI 展示。
5. **顶部标题**：不能始终显示"本周工作"；周/月/季度/全览对应"本周工作 / 本月工作 / 本季度工作 / 全部工作"；未完成/已完成/回收站对应显示各自标题。
6. **周日期条**：只在"周 + 当前周期"时显示；月、季度、全览不显示；未完成、已完成、回收站不显示。
7. **顶部最右侧日期选择器**：日历图标和文字区域横向排列，不允许竖向挤压。
8. **图标**：应用内品牌图标、Windows 标题栏图标、Windows 任务栏图标都必须使用新版 Mac 白底正式图标；不允许使用 CSS 文字图标或老版本图标。
9. **默认卡片密度**：应用首次打开默认是"默认"全尺寸卡片，不是速览；速览模式仍可手动切换。
10. **速览卡片**：三个核心信息块必须横向三等分铺满一行，不允许右侧明显留白；默认全尺寸卡片仍保持 2×2 meta grid。
11. **新增任务**：新增任务默认继承当前 `selectedDate`，避免保存后因为日期不在当前筛选范围内而看起来像保存失败；保存失败必须 toast 明确提示。
12. **浏览器默认右键菜单**：Tauri 正式界面内不应暴露浏览器默认右键菜单；自定义右键区域使用项目内 popover；非自定义右键区域应 `preventDefault` 或无反应。

---

## 15. App Shell 固定布局与滚动区域规范

> 来源：Windows 实机滚动行为修复（commit `6a0fafd`）  
> 适用范围：Windows Tauri 端，跨平台 UI 基础约束

### 15.1 Shell 层级规则

Seqra Windows 端采用固定 App Shell 结构，整个视口禁止页面级滚动：

```
┌──────────────────────────────────────┐
│ .app-shell (grid, 100vh, hidden)     │
│ ┌───────────┬──────────────────────┐ │
│ │ .sidebar  │ .workspace (flex-col) │ │
│ │ (100vh)   │ ┌──────────────────┐ │ │
│ │           │ │ workspace-header │ │ │
│ │ brand     │ │ (固定顶部)        │ │ │
│ │ views     │ ├──────────────────┤ │ │
│ │ quick     │ │ workspace-content│ │ │
│ │ search    │ │ (flex:1, scroll) │ │ │
│ │ ┌───────┐ │ │                  │ │ │
│ │ │modules│ │ │  task cards      │ │ │
│ │ │scroll │ │ │  daily board     │ │ │
│ │ └───────┘ │ │  summary         │ │ │
│ │           │ │  canvas          │ │ │
│ │ personal  │ │                  │ │ │
│ │ (底部固定)│ └──────────────────┘ │ │
│ └───────────┴──────────────────────┘ │
└──────────────────────────────────────┘
```

### 15.2 固定区域（禁止滚动）

| 区域 | CSS 关键属性 |
|---|---|
| `html` / `body` | `height: 100vh; overflow: hidden` |
| `.app-shell` | `height: 100vh; overflow: hidden; display: grid` |
| `.sidebar` | `height: 100vh; overflow: hidden; display: flex; flex-direction: column` |
| `.workspace-header` | `flex-shrink: 0`（位于 workspace 顶部，不随内容滚动） |
| `.workspace-subpage-header` | 同理 `flex-shrink: 0` |

### 15.3 可滚动区域

| 区域 | CSS 关键属性 | 说明 |
|---|---|---|
| `.workspace-content` | `flex: 1 1 auto; overflow-y: auto; min-height: 0` | 主内容区：任务卡片、今日任务、任务总结、Canvas |
| `.modules-section` | `flex: 1 1 auto; overflow-y: auto; min-height: 0` | 左侧栏模块列表，超出高度时内部滚动 |
| `.task-grid` | 无额外 overflow，由父级 `.workspace-content` 提供滚动 | — |
| `.daily-board` / `.summary-board` | 同上 | — |
| `.task-canvas-body` | `overflow: auto` | Canvas 画布区域独立滚动 |

### 15.4 Sidebar 内部布局

Sidebar 为 flex column 布局，内部分为三个区域：

| 区域 | 包含内容 | CSS |
|---|---|---|
| `.sidebar-main`（上部） | 品牌区、周期视图、日历周期、快速查看、工作辅助、搜索、模块 | `flex: 1 1 auto; overflow: hidden` |
| `.modules-section`（中部可滚动） | 模块列表（全部 + 各模块按钮） | `flex: 1 1 auto; overflow-y: auto` — 唯一可滚动的侧栏区域 |
| `.personal-data`（底部固定） | 回收站、设置 | `flex: 0 0 auto; margin-top: auto; border-top: 1px solid var(--line)` |

### 15.5 Workspace 内部布局

Workspace 为 flex column 布局：

| 层级 | 元素 | CSS |
|---|---|---|
| 1. 固定头部 | `.workspace-header` / `.workspace-subpage-header` | `flex-shrink: 0` |
| 2. 滚动内容 | `.workspace-content` | `flex: 1 1 auto; overflow-y: auto` |

### 15.6 禁止事项

- 禁止在 `body`、`html`、`.app-shell` 上设置 `overflow: auto` 或省略 `overflow: hidden`
- 禁止在 `.sidebar` 整体上设置 `overflow-y: auto`（整个侧栏不应滚动）
- 禁止给 `.sidebar-main` 设置 `overflow: auto` 或 `overflow-y: auto`
- 禁止模块列表区域不设 `overflow-y: auto` 导致超长时挤走底部个人数据区
- 禁止 workspace 内容区无独立滚动容器，导致页面级滚动条出现

### 15.7 验证标准

1. 窗口最大化时，滚动任务列表：左侧栏不动、顶栏不动
2. 缩小窗口高度：模块区域出现内部滚动条，个人数据区保持在底部可见
3. 增加大量模块：只有模块列表区域滚动，品牌区/搜索/个人数据区不受影响
4. 进入今日任务/任务总结/Canvas：标题栏固定，内容区域独立滚动

---

## 16. 变更记录
