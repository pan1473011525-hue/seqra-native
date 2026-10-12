# Penpot 本地部署

- 本地入口：http://localhost:9001
- 启动程序：/Users/monarch/Applications/Penpot.app
- 运行文件：/Users/monarch/.local/share/penpot
- 使用说明：/Users/monarch/.local/share/penpot/使用说明.md
- 账号信息：/Users/monarch/.local/share/penpot/本地登录信息.txt（仅当前用户可读）
- Penpot 与 MCP 对应官方版本：2.18.0。
- MCP 地址：http://localhost:4401/mcp；Codex 连接名：penpot-local。
- 插件清单：http://localhost:4400/manifest.json。
- 已完成：页面访问、账号登录、设计文件创建与读回、容器停止与重启后数据保留、MCP 握手与工具枚举。
- MCP 插件已连接并完成设计写入。日常查看、编辑和导入备份不需要开启 MCP 插件；仅后续自动化编辑时需要连接。

Seqra 设计文件：
http://localhost:9001/#/workspace?team-id=9187c8ec-7c9d-8051-8008-b421aac16f9f&file-id=9187c8ec-7c9d-8051-8008-b421ca65ccef&page-id=9187c8ec-7c9d-8051-8008-b421ca65ccf0

第二轮细化完成（2026-09-28）：6 张画板，包括今日默认、居中详情、滚动状态、组件、规范和微交互状态参照；12 个库组件、39 个设计变量和 8 个文字样式。294 个文本节点使用可编辑的思源黑体。已修正实际文本与样式库行高，图标文字使用布局居中。

最新预览、原生 `.penpot` 备份及交付说明位于本目录的 `penpot/revision-2/`，首版文件保留。原生文件已通过 ZIP 完整性检查，六张画板已导出并检查。后台读回保存版本为 revision 22。

字体代理所需的设计字体已加入本地缓存，启动脚本会恢复该缓存配置。本次设计的三张界面 PNG 已成功导出；这不代表所有字体字形都已离线缓存。

空间内画布外观完整保留；本次未修改 Seqra 应用代码。Penpot 原型提供首张任务卡的打开和返回状态切换，真实 3D 翻面与独立滚动按设计稿内规范实现。
