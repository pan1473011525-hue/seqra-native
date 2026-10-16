# macOS 2.8.4（288）主线合并与 DMG 交付

日期：2026-10-16。

- 拖动反馈提交：`9eddcb2`。
- 发布源码：`b6417df91e9b41334dff36a00d867113746e0fd5`，由 `493ad2f` 快进合并至本地 `main`，未推送远程。
- 从该固定主线提交 `git archive` 到 `/tmp/seqra-284-release-20261016/source` 构建；安装包没有包含原工作区的 Android 未提交改动。
- 交付：[序格-2.8.4-arm64.dmg](/Users/monarch/Documents/工作快速排期/安装包/Seqra-2.8.4/序格-2.8.4-arm64.dmg)。正式位置为 `/Users/monarch/Documents/工作快速排期/安装包/Seqra-2.8.4/`。
- SHA256：`e41af550a7630b918680c742dff7e6231371e8c6617ee595506645e38f1a4ff0`。

Release 构建、版本工具、最终 DMG 校验、挂载应用深度签名校验通过。最终包为 2.8.4 / 288、bundle ID `com.local.xiaomaplan.native`；主程序、内嵌 Node 及 SQLite 原生模块均为 arm64，没有开发机绝对路径动态库依赖。

最终挂载应用重新通过 Node/Express/SQLite、HTTP 健康检查、授权配对、TLS、重复启动保护、停止/重启、端口冲突与恢复验证。23 个服务源码文件与固定快照匹配；1074 个应用文件已记录哈希，未夹带本地任务数据库或安全材料。

8 项重点排序回归结果沿用上一轮，已确认本次发布的 TodayPage、GlassWorkspace 与测试文件没有功能变化。原生拖动源与取消反馈已检查；完整原生松手排序、窗外释放及自动滚动仍由用户实测验收，不将自动化工具未完成的拖放称作通过。

打包退出清理删除 9 个构建目录和 2 个临时应用，最终镜像检查后已注销挂载应用并卸载；额外临时 DMG 比对正式文件哈希后删除。10 个登记构建路径均已不存在，没有遗留本次 `.app`。775 个受保护文件及原工作区状态复核不变。

详细 `BUILD-PROVENANCE.json`、`APP-FILES.json`、交付说明、SHA256 清单与构建/签名/同步/清理日志均在正式交付目录。源码快照、DerivedData/Logs 和此前 `.xcresult` 保留供复核。
