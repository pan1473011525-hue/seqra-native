# 序格 Windows 2.8.1 · Mac 交互同步验证

2026-10-12。开发分支：`codex/windows-2.8-desktop-parity`。

Mac 2.8.1 改动已通过独立提交 `72019d3` 合入本地 `main`，主线整理至 `c548e75`，没有将 Windows 开发提交带入主线。Windows 分支通过 `8f9bca5` 合并该主线，再同步本轮五项交互。两条分支均未推送；Windows 开发代码仍独立。

## 本轮行为

1. 今日页日期文字（含星期、农历）点击回到今天，日历图标单独选择日期，键盘入口保留。
2. 详情右上角为弱化的“标记完成 / 重新打开”，右下角为强调色“完成编辑”。结束编辑会先保存备注，保存失败保留草稿；慢速保存无需再次点击。
3. 备注查看和双击编辑使用同一个 textarea，字体、列宽、字间距、行距和滚动位置保持一致；根据实际内容测量高度，长备注独立滚动。Enter / F2 进入编辑，Escape 放弃当前备注草稿，Ctrl+Enter 保存。
4. 从详情进入编辑，在同一个 720px 宽容器中由 400px 向上下展开至 680px，并淡入表单；矮窗口限制高度，字段区滚动，底部按钮可见。保存或取消收回详情，减少动态效果时关闭动画。其他入口的直接编辑和子任务编辑维持原有返回逻辑。
5. 空间画布增加“显示已完成”开关，默认显示，并记忆本机选择；只改变任务卡片显示，完整统计、分支进度、列表和业务数据保持原状。

## 验证

- 16 组 Chromium 浏览器回归，**345 项通过，未捕获异常 0**；新增交互套件 23 项，覆盖日期点击、长备注排版与滚动、慢速保存、同容器展开、失败保留草稿、保存/取消、矮窗口、减少动态效果、画布过滤与本机记忆。
- 46 项编号逻辑检查及网络契约套件通过。
- TypeScript / Vite 生产构建、`cargo xwin check --locked` Windows x64 目标检查、Windows x64 Release 与 NSIS 交叉打包通过。
- 已查看最终详情、编辑器、画布过滤截图；全套回归同时覆盖数据明细焦点恢复、子任务编辑、任务/周期/空间/设置等现有入口。
- 实际安装器已解包并与便携包逐文件比较；957 个包内文件、57 个源码/配置、14 个共享服务文件匹配。前端 dist 与本机生产构建一致；ZIP CRC 通过；主程序、Node 和 SQLite 原生模块为 x64。无用户数据库、服务数据、私钥或证书文件。

浏览器验证使用虚构数据和 Tauri 命令模拟，不是 Windows 实机验收。本轮未执行 Windows 安装/升级/卸载、WebView2、中文输入法及多档 DPI 验收；安装器和程序未正式签名。构建保留已有的混合导入、旧库未使用代码及跨平台打包提示。

## 交付

- [Windows x64 安装器](../../../安装包/Seqra-2.8.1-windows-installer.exe)
- [完整便携 ZIP](../../../安装包/Seqra-2.8.1-windows-portable.zip)，解压后运行 `Seqra.exe`，保留 `resources` 目录。
- [包校验与哈希](package-verification.json)、[SHA256SUMS](SHA256SUMS)、[测试统计](validation-summary.json)、[浏览器日志](browser-tests.log)、[逻辑日志](unit-tests.log)、[原生检查](windows-check.log)、[打包日志](windows-build.log)。
- 界面：[详情](interaction-details.png)、[编辑器及失败保留草稿](interaction-editor.png)、[隐藏已完成的画布](interaction-canvas-filter.png)。

安装器 SHA-256：`7fb59be861a13354bee4ce91b911ee601af28953901892864d256eab9c8c481f`

便携 ZIP SHA-256：`5283db05c1bac074aab72360c17d8032a301bc6c42999252694a45a3915bd6cd`
