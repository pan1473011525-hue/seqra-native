# 空间、任务进度与数据弹层回归

验证日期：2026-10-12。范围为当前 Windows Tauri 源码、Mac 2.8 主线行为对照、Chromium 渲染和模拟 Tauri 数据仓库。没有读取用户数据库，没有访问模型计费接口，也没有使用真实 Windows 设备。

## 空间与任务筛选

`windows-tauri/tests/space-parity-browser.mjs`：47 项通过，浏览器未捕获错误为 0。结果见 [space-parity-browser-tests.json](space-parity-browser-tests.json)。

- 空间创建、完整资料编辑、重命名、分支创建与重命名、任务挂入和分支内新建均模拟写入失败；编辑框保留文字、图标、颜色和选择状态，重试可成功。
- 同一轮事件中连续两次提交只产生一次仓库写入；完整空间编辑使用一次原子保存，一次撤销恢复所有资料字段。写入期间 Escape 不会丢失编辑框。
- 分支任务选择对齐 `native-mac/Seqra/SpacePage.swift`：仅未归属空间的执行任务，包含已完成任务，按手动顺序显示；不会误纳其他空间内未分支的任务。分支内新建默认开始日和截止日均为今天。
- 空间图标采用 Mac `SeqraSidebarView.swift` 的 20 个标准标识及排列，映射遵循 `LucideIcon.swift`；兼容此前 Windows 已保存的图标标识。总览、画布、列表读取实际保存的图标和颜色。
- 画布任务支持 Enter 打开、详情关闭后回到原卡片、Shift+F10 菜单、右键设今日重点和移入回收站；列表任务菜单同步重点状态，未分支任务可以移入回收站。详情弹出时不缩放背景画布。
- “长期未更新”用本地零点向前 14 天的真实时刻比较，覆盖 Asia/Shanghai 下 UTC 字符串跨本地日期边界的两侧。
- 保存截图检查发现并修正 `.v2-list-branch-name` 的 `flex: 0` 导致中文逐字换行；加入单行尺寸断言。

已人工检查保存截图：[画布](space-parity-canvas.png)、[列表](space-parity-list.png)。

## 任务进度与失败恢复

`windows-tauri/tests/task-progress-browser.mjs`：22 项通过，浏览器未捕获错误为 0。结果见 [task-progress-browser-tests.json](task-progress-browser-tests.json)。

覆盖备注启动任务进度、关闭与恢复跟随子任务、真实开始/完成时间、撤销与重做的状态及偏好、撤销写入失败后重试、父任务完成确认的 Tab 焦点与 Escape、确认完成不伪造子任务完成、偏好存储配额失败后正文仍与仓库一致、连续设置两个今日重点时不丢失更新。

## 数据统计弹层

`windows-tauri/tests/data-metrics-browser.mjs`：41 项通过，浏览器未捕获错误为 0。结果见 [data-metrics-browser-tests.json](data-metrics-browser-tests.json)。

依据 Penpot 14-data 将顶部改为无背景纯统计，状态分布按待开始、规划中、推进中、已完成分别显示横条，两块分布面板为 230px 高；1040 / 1600 / 1248px 视口均无横向溢出。

统计弹层补充有名称的模态对话框语义、关闭按钮、初始焦点、Tab / Shift+Tab 循环、Escape 关闭与来源焦点恢复，覆盖 React StrictMode 的挂载清理重复执行和背景快捷键阻止。单击或 Enter 仅打开详情并留在数据页；双击或右键“打开任务页”才改变路由；右键“编辑任务”打开真实表单并持久化更新。菜单、编辑、详情关闭时各自恢复对应来源，不穿透关闭底层明细。鼠标单击保留 300ms 双击判定窗口，键盘立即响应。

明细按截止日排序，完成率包含全部任务；完成/逾期指标准确过滤。状态点按任务状态或逾期显示，不使用优先级；行内展示空间、截止日期和显示状态。空列表仍可键盘关闭。空间进度圆点优先采用用户保存的空间颜色。

已人工检查保存截图：[数据概览](14-data-parity.png)、[数据统计弹层](data-metric-dialog.png)。

## 执行方式与边界

在 `windows-tauri` 目录设置 `PLAYWRIGHT_MODULE` 指向本机 Playwright，然后分别执行上述三个 `.mjs` 脚本，使用本地 Vite 1420 服务。数据、写入失败和延迟均由页面初始化时注入的仓库模拟提供；保存截图中的任务为测试样本。`npm run build` 的 TypeScript 与 Vite 构建通过。

这些证据验证交互和失败恢复，不替代真实 Windows 上的输入法、窗口生命周期、凭据库、安装升级与多显示器 DPI 验收。该部分设备验收由主任务统一列明。
