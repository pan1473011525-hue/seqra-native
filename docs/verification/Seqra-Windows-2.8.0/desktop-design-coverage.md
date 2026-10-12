# Windows 2.8.0 · 桌面设计与行为覆盖

核对日期：2026-10-12。实现分支：`codex/windows-2.8-desktop-parity`。产品行为以 Mac 主线 2.8.0 为基线，外观以[已确认的 Penpot 全套设计](../../../design-previews/seqra-glass-redesign-2026-09-27/penpot/full-suite/README.md)为依据。本表记录画板对应的真实入口、实现和验证证据；41 张画板包含组件规范、状态和目录，并不等于 41 个应用路由。

Windows 保留相同的信息架构、任务和空间语义、配色、尺寸及交互关系。系统标题栏、Ctrl 快捷键、Windows 凭据、通知区域和资源管理器采用所在操作系统的实现。

## 画板到实现

| Penpot 画板 | Windows 路由 / 入口 | 已落实的行为 | 证据与验证边界 |
| --- | --- | --- | --- |
| 01 今日 | 今日 · TodayPage / TaskRow | 当日重点、继承与去重、拖动排序、Alt+方向键排序、后续任务、完成折叠；关系列按文件夹 / 分支居中对齐 | `browser-tests.json`、`cycle-today-browser-tests.json`；截图 `11-today-relations.png` 已目检 |
| 02–03 详情与长内容 | 任务卡 / 行 → TaskDetailOverlay | 全窗口居中的 720×400 翻面详情；固定头尾、备注 / 子任务独立滚动、备注持久化、来源焦点恢复 | `browser-tests.json` 覆盖 1040 / 1248 / 1600 宽度和两个独立滚动区；`02-detail.png`；不是逐帧 Windows 动效验收 |
| 04–06 组件、规范、控件状态 | theme / desktop.css / ui / fields | 暖米纸、陶土橙、主按钮白字、200px 侧栏、语义按钮、焦点轮廓、减少动态效果；共享弹层避让、键盘与错误反馈 | 主题和减少动态效果见 `desktop-preferences-tests.json`；白字及布局见 `cycle-today-browser-tests.json`；没有宣称全部 hover / pressed / 动效逐像素核对 |
| 07–09 周 / 月 / 季度 | 周期 · CyclePage / dates | 周月季切换、上一 / 下一周期、回到本期、状态、跨期 / 截止日复核、清除；时间轴标题和进度条可键盘打开任务与菜单 | `cycle-boundary-tests.json`：两时区、2000–2040 年月季连续覆盖、闰日与月末切换、92 天季度末尾；`cycle-today-browser-tests.json`；`12-cycle-quarter.png` 已目检 |
| 10–11 任务与复核 | 任务 · TaskPage | 分组、状态、逾期、已完成折叠、待安排 / 长期未更新 / 待确认完成；长期未更新以本地午夜划分 | [任务页回归 28/28](task-page-browser-tests.json) 覆盖逾期分组、工作流顺序、复核和固定关系列；`space-parity-browser-tests.json` 专测午夜两侧时间戳；`04-tasks.png` |
| 12–13 我的空间与分支 | 侧栏「我的空间」 / SpacePage / SpaceSheets | 按设计 12 展示大卡片、真实任务 / 分支计数、卡片菜单和暂不分类任务区；按设计 13 展示空间名 / 描述、视图切换、新建分支和设置的顶栏，以及无包围卡片的开放列表、分支折叠 / 标题右侧添加任务、固定关系列；概览与画布使用已保存的空间颜色 / 图标；分支有 Mac 六种明暗主题颜色、按稳定 ID 持久化、恢复自动配色，列表 / 画布一致；编辑为原子提交 | [空间回归 47/47](space-parity-browser-tests.json)，含 20 个 Mac 图标、失败草稿保留、双击只保存一次、一次撤销恢复全部资料；[新增空间设计入口 21/21](space-design-browser-tests.json)、[概览截图](15-space-overview.png)、[开放列表截图](16-space-open-list.png)，并保留 `space-parity-canvas.png`；分支颜色[逻辑 8/8](branch-color-preferences-tests.json)和[浏览器 17/17](branch-color-browser-tests.json)覆盖持久化、重命名、明暗主题、写入失败回退、恢复自动、其他分支不受影响及 Escape 返回来源焦点 |
| 14 数据 | 数据 · DataPage | 日期范围指标、状态分布、空间进度、指标任务明细；明细任务可打开详情 | `browser-tests.json` 路由布局；[指标弹层回归 41/41](data-metrics-browser-tests.json)，覆盖初始焦点、正反 Tab、顶层 Escape、快捷键阻止、完成 / 逾期筛选、空列表与打开真实任务详情，Mac 单击 / 双击语义、右键 / 键盘任务菜单、编辑保存、空间进度明细；[指标截图](data-metric-dialog.png)、[数据页截图](14-data-parity.png)、`05-data.png` |
| 15–16 总结与历史 | 数据 · 总结 / 历史 | 基于真实完成证据的本地总结、智能生成、编辑、版本留存、内容搜索、删除选定版本 | [总结回归 19/19](summary-browser-tests.json)，`summary-validation.md`；截图 `10-summary.png`、`11-summary-history.png`；模型收费接口未发真实生成请求 |
| 17 通用设置 | 设置 · 通用 | 六主题、默认负责人、开机启动、关闭隐藏 / 退出、恢复窗口、减少动态效果；失败按原生状态回退 | `desktop-preferences-tests.json` 12 项、原生窗口几何测试 5 项；`10-desktop-settings.png` 已目检；注册表、托盘、多显示器运行待 Windows 实机 |
| 18、31 本机网络与配对 | 设置 · 同步 / SecureSyncSection | 启停服务、协议 5 安全配对、TLS 证书固定、绑定设备身份、设备撤销、手动同步；本地修改与同步桥接 | `network-ui-tests.json`、`sync-store-browser-tests.json`、`network-validation.md`；原生隔离 TLS 测试和服务测试不代替手机 / Windows 实网联调 |
| 19 模型 | 设置 · 模型 / SummarySettings | DeepSeek、OpenAI、自定义兼容端点、模型、密钥保存 / 删除、连接测试；密钥不写入 localStorage | `summary-browser-tests.json`、`summary-validation.md`；[模型 / 备份设置回归 30/30](model-backup-settings-tests.json)、`16-model-settings-page.png`；原生密钥读写的操作系统行为待 Windows |
| 20 备份与关于 | 设置 · 数据 | 自动备份、保留上限、手动备份、选择恢复、目录入口和版本；列表错误可重试，恢复失败不宣称成功 | [模型 / 备份设置回归 30/30](model-backup-settings-tests.json)、`17-backup-settings.png`；原生生产备份 / SQLite harness 与 store 队列验证；目录通过原生命令限制至应用目录；真实 Explorer 打开待 Windows |
| 21 回收站 | 回收站 · TrashPage | 15 天保留、恢复、逐条永久删除、清空确认；删除日期按本地时区显示；独立删除子任务可见、恢复父任务同时恢复尚未永久清理的家族成员、恢复已删父任务下的子项时恢复父任务 | [回收站事务回归 9/9](trash-parity-browser-tests.json)、`07-trash.png`；测试使用隔离 store，不把静态截图当作数据操作证明 |
| 22–24 新建、编辑任务 / 子任务 | 新建任务 / 编辑 / TaskSheet | 标题、备注、关联、状态、优先级、负责人、颜色、日期；子任务归属继承；失败保留草稿、重试无重复 | `browser-tests.json` 保存失败 / 重试 / 父子原子归属；[进度与确认回归 22/22](task-progress-browser-tests.json) 自动 / 手动进度、确认与撤销失败 |
| 25–26 新建 / 编辑空间 | 新建空间 / 空间编辑 | 20 图标、颜色、标题、说明，失败保留草稿，原子编辑和撤销 | `space-parity-browser-tests.json`，含同一帧双击、保存中禁止关闭 |
| 27 日历与范围 | 任务日期 / 今日日期 / fields | 起止范围约束；方向键、Home / End、PageUp / PageDown、Enter；底部向上避让；今天早于最小日期时禁用 | `fields-keyboard-tests.json` 16 项；`13-calendar-keyboard.png` 已目检，弹层不改变任务表单滚动位置 |
| 28 字段选择与校验 | TaskSheet / MenuField | listbox / option、选中状态、方向键 / Home / End / Space、关闭焦点恢复；空标题禁止保存，截止日不早于开始 | `fields-keyboard-tests.json`，含嵌套 Escape 不关闭外层表单；通用表单保存由各页面验证 |
| 29–30 分支与添加已有任务 | 分支菜单 / SpaceSheets | 创建 / 重命名、仅从未分类主任务中选入（包含已完成）、顺序保留、快速新建当天任务、正确关联 | `space-parity-browser-tests.json`，含失败不丢选择、重试仅添加选定任务 |
| 32 全局搜索 | 顶部搜索 / Ctrl+F | 标题 / 备注 / 负责人搜索、结果与无结果、Enter 打开首项、Escape 清空关闭 | Shell 源码核对；不是单独的全搜索状态截图或穷举键盘验收 |
| 33–34 确认 | 删除、清空、存在未完成子任务时完成、空间操作 | 共享确认弹层，取消不改变数据，明确确认后执行；顶层 Escape 和焦点环 | [进度与确认回归 22/22](task-progress-browser-tests.json) 完成确认、8 次 Tab、取消与顶层 Escape；空间取消删除见 `space-parity-browser-tests.json` |
| 35 空状态 | 今日、任务、空间、回收站 | 使用相同空状态层级和适当创建 / 返回入口 | 各页面实现与路由核对；未单独为每种空状态保存对应截图 |
| 36–37 反馈与生成状态 | Toast、表单、同步、总结 | 成功 / 失败消息、保存中防重、生成 / 取消 / 重试；取消后迟到结果不入历史，离开页面终止生成 | `summary-browser-tests.json`、`desktop-preferences-tests.json`、`space-parity-browser-tests.json`、`network-ui-tests.json` |
| 38 明细、菜单、工作文件夹 | 数据指标、任务右键 / Shift+F10、详情工作文件夹 | 任务菜单共享操作、方向键 / Escape / 焦点恢复；关联本机工作文件夹并通过 Explorer 打开 | 周期 / 空间菜单行为已浏览器验证；Windows 文件夹选择 / 打开保留至实机验证 |
| 39 备注编辑与键盘 | 详情备注 / TaskDetailOverlay | 即时编辑持久化，文本撤销不触发应用撤销，长备注独立滚动 | `browser-tests.json` 备注与文本撤销；原生输入法组合与系统滚动效果待 Windows |
| 40 画布参照 | 空间 · 画布 | 保留树形节点、连线、缩放、平移、小地图和工具条；补齐真实图标 / 颜色、任务键盘、右键菜单；弹层阻止背景缩放 | `space-parity-browser-tests.json`；`space-parity-canvas.png`；参照保留结构，不声称历史截图与当前主题逐像素相同 |
| 41 设计目录 | 本文 / Penpot 本地目录 | 将设计稿页和应用入口建立对应关系；这张画板本身属于设计交付索引 | 此表与 Penpot README，不增加无业务意义的应用页面 |

## 实际视觉核对范围

补充回归：空间行为 47 项、空间新设计入口 21 项、数据指标 41 项、任务进度 / 确认 22 项、回收站事务 9 项、分支颜色 8 项逻辑和 17 项浏览器、模型 / 备份设置 30 项测试均通过，未捕获浏览器异常为 0；上述结果分别链接至本目录实际 JSON。空间画布 / 列表截图由该模块负责人目检，指标截图也单独保留。

本轮直接打开对照的设计图包括 01 今日、07 周、09 季度、10–11 任务、12–13 空间、17 设置、40 画布参照，并检查了对应的当前 Windows 渲染截图 `11-today-relations.png`、`12-cycle-quarter.png`、`10-desktop-settings.png`；另检查了日历弹层 `13-calendar-keyboard.png`、分支颜色 `14-branch-colors.png`，以及 `03-cycle.png`、`04-tasks.png`、`space-parity-canvas.png`、`space-parity-list.png`，并将改造后的 `15-space-overview.png` 与 `16-space-open-list.png` 直接对照设计 12 / 13，确认大卡片、概览未分类区域、列表顶栏与开放分支结构。其他截图及各子模块的独立报告保留为可审阅证据。未进行 41 张设计图逐张像素差分，也未声称六个主题的全部页面组合已完成视觉验收。

浏览器截图与交互测试在 macOS 上使用 Chromium、虚构测试数据和隔离的 Tauri 命令 mock。日期、持久化、安全请求、备份和窗口几何另有直接引用生产代码的测试。二者合用可以核对业务与界面行为，但不能证明 Windows WebView2、系统字体、不同 DPI、IME、托盘、开机启动和安装升级在实际 Windows 设备上已经通过。

## 打包脚本与实机边界

Windows PowerShell 与 macOS 交叉打包脚本共享 `windows-runtime.json` 的 Node / SQLite 版本及 SHA-256。Windows 脚本先校验下载、以 `npm ci` 安装锁定依赖、对每次原生命令检查退出码，再生成当前版本安装器和包含运行时的完整便携 ZIP。PowerShell 两个脚本已通过官方 PowerShell 解析器静态检查（`powershell-parser.json`），尚未在 Windows 执行，因此该项按原生打包链实机验收记录。

最终安装器 / ZIP 的内容、哈希和交叉构建结果应以本目录最终更新的 `package-verification.json`、`SHA256SUMS` 和构建日志为准。对上述 UI / 业务测试的通过记录，不用于替代实际安装、升级、卸载、Windows 与 Mac / iOS 多端同步或操作系统集成验收。
