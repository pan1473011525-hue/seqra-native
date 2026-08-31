# Seqra macOS 界面基线与功能对照

日期：2026-08-24
分支：`codex/seqra-macos-ui-v2`

## 输入基线

- 产品与视觉输入：`PRODUCT.md`、`seqra-v2-complete-preview-function-audit.md`、`seqra-v2-interface-update-steps-v1.md`、iOS/Mac 与 Windows/Mac 对齐审计、macOS UI spec、`CHANGELOG.md`。
- 原生结构基线：三栏 `220 / flexible / 320`，最小窗口 `1120 × 720`，空间画布常量 `240 / 16 / 300 / 48`，缩放 `0.5...1.6`。
- 开发基线构建：改造前 Debug `xcodebuild` 成功。
- 高保真基线：`seqra-modern-eastern-complete-preview-v1.html/.png`（`2048 × 1280px`）。

## 功能对照

| 区域 | 冻结功能 | 正式实施点 |
|---|---|---|
| 左栏 | 今日/周期/任务/数据；空间总览和项目；设置/回收站 | 主导航和空间保留计数；不显示独立空间主按钮；设置、回收站无计数 |
| 顶栏 | 当前路由、全库搜索、新建任务 | 保留行为，标题使用现代宋体，底色与工作区同族 |
| 今日 | 按日重点、继承、排序、完成、普通任务 | 压缩标题/日期区，重点卡保持 `108pt` 主导权重 |
| 周期 | 周/月/季、状态筛选、周期导航、甘特 | 保留全部时间轴行为，只改主题与通用组件 |
| 任务 | 五组状态、折叠完成、右键操作 | 行转为弱分隔连续列表，选中/hover 再提升色彩 |
| 数据 | 周期统计、状态分布、空间进度、汇报 | 统计收敛为轻量指标条，不改数据口径 |
| 空间 | 总览、画布、列表、分支/未分配 | 画布结构与几何冻结；只移除玻璃材质并适配颜色 |
| 设置 | 六主题、动效、备份、LAN 同步、关于 | 六主题转为矿物蓝/朱砂/松石/熟紫/深赭同色系 |
| 回收站 | 恢复、彻底删除、清空确认 | 页内可显示影响数量，侧栏入口不显示任何数量/角标/圆点 |
| 右栏 | 概览/空间/任务三态 | 任务态顶部锁定“工作文件夹 → 今日重点 → 关闭”，元信息、备注、子任务、编辑、回收站保留 |

## 数据边界基线

- `PlannerTask`、`ServerTaskDTO`、`WorkspaceSyncRequest`、`ServerWorkspaceSnapshot` 不含工作文件夹字段。
- 本机关联仅由 `TaskFolderLinkRepository` 读写 `task_folder_links.folder_path`；远端任务合并不访问该表。
- 今日重点使用 `daily_task_placements`，唯一性为 `date + task_id`；增删排序变更进入持久队列并参与 LAN 同步。

## 已完成的阶段证据

- 修订后完整高保真 HTML：`design-previews/seqra-modern-eastern-complete-preview-v1.html`
- `2048 × 1280px` 高保真 PNG：`design-previews/seqra-modern-eastern-complete-preview-v1.png`
- 原生 Debug 今日页：`design-previews/seqra-macos-final-today-debug.png`
- 契约回归：`native-mac/Tests/MacUIDataBoundaryValidation.swift`

## 最终功能与数据回归

| 项目 | 结果 | 证据 |
|---|---|---|
| macOS Debug 构建 | 通过 | `xcodebuild`，arm64，macOS 14.0 deployment target |
| 自然周期边界 | 通过 | `CycleCalculatorBoundaryValidation.swift`，周/月/季度 6 例 |
| UI/数据静态契约 | 通过 | `MacUIDataBoundaryValidation.swift` |
| 今日重点本地行为 | 通过 | `DailyFocusRepositoryValidation.swift`：添加、取消、排序、跨日期隔离、同步队列 |
| 今日重点 LAN 同步 | 通过 | `npm --prefix server run verify:v2-sync`：添加、幂等冲突、排序、同步 |
| 工作文件夹本地行为 | 通过 | `TaskFolderLinkRepositoryValidation.swift`：未绑定、已绑定、丢失、重新链接、任务更新保持、移除 |
| 服务端数据边界 | 通过 | 隔离临时服务端数据库无 `task_folder_links`；`sync_events.payload_json` 无 folder/bookmark/file URL |
| macOS Release 构建 | 通过 | 项目既有 `scripts/package-native-mac.sh` |

工作文件夹验证使用临时 SQLite 和临时目录，不接触用户数据。`PlannerTask`、`ServerTaskDTO`、同步请求/快照均不含路径字段；任务更新后本地关联仍存在。目录丢失时保留本地关联供右栏提示重新链接/移除，重新链接和移除均通过实际仓库测试。

今日重点验证使用临时 SQLite：同日添加、取消和排序正确，不同日期互不覆盖；add/remove/reorder 均进入现有持久同步意图队列。LAN 验证继续使用既有 `daily_task_placements`，未改 schema、协议或 API。

## 最终视觉与可访问性回归

- 常用窗口：`1531 × 893pt`；当前最小窗口：`1120 × 720pt`。两者均无横向溢出，今日重点的状态、日期、进度和逾期文本完整显示。
- 高保真 PNG 为 `2048 × 1280px`；实际打包版窗口截图为 `2508 × 1536px`，长任务名、长备注、标签和计数按既有截断/滚动规则工作。
- 回收站空态、设置长页滚动、任务长列表、空间总览/列表均完成视觉检查。
- 六套主题均实际启动截图：矿蓝米纸、夜青、米纸、松烟、熟紫、深赭；暗色主题无白缝或玻璃材质残留，正文和状态文字可读。
- 任务右栏三操作保持“工作文件夹 → 今日重点 → 关闭”，Tooltip、状态化可访问名称和 Escape 关闭保留；概览、空间、任务三种右栏状态均已截图。
- `SeqraMotion` 同时尊重应用内“减弱动效”和 macOS `accessibilityDisplayShouldReduceMotion`；系统按钮/表单保留键盘焦点行为，现有 Command-N、Command-Z、Shift-Command-Z 与 Escape 快捷键通过源码审查。
- 全部新增/调整功能图标继续来自本地 Lucide；没有新增 `Image(systemName:)` 功能图标。

## 空间画布冻结验证

- `SpacePage.swift` 的生产改动仅为两处玻璃材质改成主题实色；其余新增代码只在 Debug 下控制截图初始模式/缩放。
- 结构常量保持 `240 / 16 / 300 / 48`，缩放保持 `0.5...1.6`；节点、间距、相机、居中、拖拽、连接线、小地图算法未改。
- 50%、100%、160% 均实际截图；100% 基线没有生产 frame/padding/position 改动，因此结构位置差为 `0pt`。

## 完整截图索引

- 完整高保真：`seqra-modern-eastern-complete-preview-v1.png`
- 打包 Release 启动：`seqra-macos-packaged-release-launch.png`
- 七页：`seqra-macos-final-today-debug.png`、`seqra-macos-final-task-debug.png`、`seqra-macos-final-cycle-debug.png`、`seqra-macos-final-data-debug.png`、`seqra-macos-final-space-overview-debug.png`、`seqra-macos-final-settings-debug.png`、`seqra-macos-final-trash-debug.png`
- 空间：`seqra-macos-final-space-list-debug.png`、`seqra-macos-final-space-canvas-50-debug.png`、`seqra-macos-final-space-canvas-100-debug.png`、`seqra-macos-final-space-canvas-160-debug.png`
- 最小窗口：`seqra-macos-minimum-window-today-debug.png`
- 六主题：`seqra-macos-theme-seqraPurple-today-debug.png`、`seqra-macos-theme-nightBlue-today-debug.png`、`seqra-macos-theme-ricePaper-today-debug.png`、`seqra-macos-theme-inkGreen-today-debug.png`、`seqra-macos-theme-sakuraPink-today-debug.png`、`seqra-macos-theme-graphite-today-debug.png`

## DMG 验收

- 最终路径：`/Users/monarch/Documents/工作快速排期/dist/Seqra-macOS-2.2.3-final-arm64.dmg`
- SHA-256：`31fde90a11d2a2ee728b9a3c32284a3823d1d119b5c50fb7b65c514e0ac7af2c`
- `hdiutil verify`：通过（复制到 `dist/` 后重新验证）。
- 只读挂载：通过；包含 `序格.app` 和 `Applications` 链接。
- App 签名结构：`codesign --verify --deep --strict` 通过；Identifier `com.local.xiaomaplan.native`；Mach-O `arm64`；版本 `2.2.3 (223)`；最低 macOS `14.0`。
- 打包数据排除：App bundle 内无 SQLite、WAL/SHM 或 `native-planner*.json`；内置 Node 和同步服务入口存在。
- 实际启动：从只读 DMG 启动后进程和窗口持续存活，未立即崩溃；随后由验收流程正常结束并卸载 DMG。
- 签名为项目现有 ad-hoc 签名，没有发布证书与公证声明。

## 最终结论

步骤文档各阶段已经按授权由自审门继续并全部完成。正式 macOS 界面、功能/视觉/数据边界/可访问性回归和最终 DMG 验收通过；没有修改 Windows、iOS 或 Android 源码。当前不存在影响安装实测的已知阻断问题。
