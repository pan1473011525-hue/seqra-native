# Windows 1.5.1-dev RC 实机验收报告

验收版本：`Seqra 1.5.1-dev`  
验收基线：`main` / `5f257cf6 fix(windows): polish final ui regressions`  
报告日期：2026-07-10

## 0. 使用说明

- 本文是 Windows 实机验收清单，不是功能开发计划。
- 当前 macOS 工作区已核对到以下正式 Tauri 产物；启动、安装、卸载与数据行为必须在 Windows 上实际执行后才可标记通过：
  - `安装包/Seqra-1.5.1-dev-windows-installer.exe`
  - `安装包/Seqra-1.5.1-dev-windows-portable.exe`
- 发现问题才修；未发现问题不修改代码、不重画 UI、不扩展同步边界。
- Canvas 仅验证本地行为。它不进入 Server、LAN 或 legacy JSON，这是正确预期。

## 1. RC 验收矩阵

| 模块 | 测试结果 | 问题 | 优先级 |
|---|---|---|---|
| Installer | **待 Windows 实机验证**。双击 installer；确认默认安装、开始菜单、卸载入口、白底新版 Seqra 图标、启动正常；卸载后 `%APPDATA%\\Seqra` 数据仍保留。Portable 也应可直接启动。 | 尚未在本报告周期内取得 Windows 实机安装/卸载证据。 | P1 |
| 数据迁移 | **待 Windows 实机验证**。使用含旧 task-card Canvas 表的旧库启动，确认自动保留为 `task_canvas_items_legacy_task_cards`，新 Canvas 为空且主排期可用；再用不含 daily/canvas 表的旧 SQLite 备份恢复，确认迁移后表存在。 | 需真实旧库与旧备份样本验证；不应修改 migration 方案，除非复现失败。 | P1 |
| Task | **待 Windows 实机验证**。新增、编辑字段/便签、软删除、回收站恢复、永久删除、周/月/季度/全览、未完成/已完成筛选、默认日期与模块继承；离线编辑后应为 pending，恢复同步后应回到 synced。 | 无当前已知语义问题。任务卡右上角不应出现同步或圆形勾标识；hover 仅编辑/删除。 | P1 |
| Module | **待 Windows 实机验证**。新增、重命名、删除、右键 popover、“全部”右键无反应、计数排除软删除、任务下拉同步更新。 | 本地功能可验；模块 metadata 出站同步仍是已记录 P1，需跨端验证后决定是否修。 | P1 |
| Daily | **待 Windows 实机验证**。默认空白；候选仅未删除且未完成任务；添加不复制任务；从今日移除不删除原任务；重启后 placement 保留；跨端 pull 后 placement 显示正确。 | Daily 排序跨设备传播尚无已确认 Windows 实机证据。 | P1 |
| Summary | **待 Windows 实机验证**。周/月/季度/全览统计、复制文本、复制表格、空状态、暗色可读；复制内容与 Mac 格式比对。 | Windows 全览与 Mac 年度 summary 范围不同，属于已记录 P2，非 RC 阻塞项。 | P2 |
| Canvas | **待 Windows 实机验证**。从任务卡空白区域双击进入当前任务 Canvas；标题/输入/选择/便签双击不误入；添加文字/图片、图片拖入、拖动/缩放、文字样式、层级、删除、重启后保留；A 任务内容不得显示在 B 任务。 | 不测试跨端同步、JSON 导出或素材上传；它们不应存在。高级多选/分组/缩放平移为 P2，不阻塞 RC。 | P2 |
| Backup | **待 Windows 实机验证**。创建 SQLite 备份、查看列表、恢复前保护备份、恢复后任务/模块/Daily/Canvas 均可读；素材目录未删除时 Canvas 图片可显示。 | Canvas 图片是本地路径引用，备份不等同素材目录打包；需验证提示文案足够清晰。 | P1 |
| Settings | **待 Windows 实机验证**。通用/任务/数据/备份/同步/关于分类切换；Esc/返回关闭；数据页 JSON 边界说明；备份页完整数据库边界说明；返回按钮尺寸与 header 对齐。 | 设置为 Modal/Sheet 而非 Mac 独立窗口，是已确认 P2 平台差异。 | P2 |
| Dark Mode | **待 Windows 实机验证**。跟随系统、浅色、深色切换与重启持久化；TaskCard、Canvas、设置、popover、输入框、日期/排序控件均无白底刺眼或黑字不可读。 | 无当前已知逻辑问题；以截图和不同系统主题验证为准。 | P2 |
| LAN | **待 Windows 实机验证**。输入 `10.100.11.86` 与 `3200` 时请求应为 `http://10.100.11.86:3200/health`；连接超时/网络不可达/接口不可用应显示可读 toast；Task push/pull、accepted 回写、冲突选择、Daily add/remove/pull 正常。 | Modules 出站 metadata 与 Daily 排序出站仍为已知 P1 边缘，不能扩大到 Canvas 同步。 | P1 |

## 2. RC 通过标准

1. Installer、Portable 均可在 Windows 正常启动，图标、开始菜单与卸载路径正确。
2. 旧数据库与旧备份迁移后应用不崩溃，主排期、Daily、Canvas 都可打开。
3. Task、Module、Daily、Backup、Settings、Dark Mode 的本地核心流程无阻断性故障。
4. LAN 在可达服务器上能完成 Task 与 Daily 的现有同步流程；不可达时只给出明确失败反馈，不丢本地修改。
5. Canvas 仍严格本地：不存在 Canvas payload、图片上传或跨端 Canvas 显示。
6. 若发现 P0/P1，先记录复现步骤、Windows 版本、Installer/Portable 产物与截图，再做最小修复；若只有 P2，进入 RC 后的独立体验修复清单。

## 3. 实机记录

| 日期 | Windows 版本 | 产物 | 执行人 | 通过项 | 失败项 / 复现步骤 |
|---|---|---|---|---|---|
| 待填写 | 待填写 | Installer / Portable | 待填写 | 待填写 | 待填写 |

## 4. 当前暂停点

- 本报告不改变任何代码、schema、Server API 或同步范围。
- 只有 Windows 实机复现到问题后才进入修复；未复现的问题保持不动。
- Canvas、canvas-assets、主题和本地偏好继续保持 local-only，不作为 LAN 验收失败项。
