# Seqra 双端设计资料

本目录集中保存 macOS 与 iOS 的共享视觉设计及评审历史。2026-10-12 整理入库；当前应用版本为 2.8.0，两端实现均已合并到各自仓库的 `main`。

## 2.8.0 设计入口

| 范围 | 说明与预览 |
| --- | --- |
| Mac 全套 41 张界面 | [设计说明](seqra-glass-redesign-2026-09-27/penpot/full-suite/README.md) · [离线预览目录](seqra-glass-redesign-2026-09-27/penpot/full-suite/index.html) |
| iOS 基础 33 张画板 | [设计说明](seqra-ios-glass-2026-09-28/README.md) · [离线预览目录](seqra-ios-glass-2026-09-28/index.html) |
| iOS 日期、详情与备注修订 | [实测修订](seqra-ios-review-2026-09-28/README.md) |
| iOS 编辑任务与日期弹层 | [编辑页修订](seqra-ios-editor-review-2026-09-28/README.md) |
| iOS 连接管理与同步反馈 | [同步修订](seqra-ios-sync-review-2026-09-28/README.md) |
| 早期方向比较 | [方向提示词](seqra-ui-directions-2026-09-05/design-prompts.md) · [参考说明](seqra-ui-reference-2026-09-05/README.md) |

下载目录后用浏览器打开 `index.html` 查看图片。GitHub 的 HTML 页面显示源码，PNG 可直接浏览。设计稿中的任务、时间和同步状态用于展示，不代表实时业务数据。

## 可编辑源与恢复

- Mac 最新全套源：[Seqra-Mac-Glass-UI-全套.penpot](seqra-glass-redesign-2026-09-27/penpot/full-suite/Seqra-Mac-Glass-UI-全套.penpot)，可导入 Penpot；首轮和第二轮源文件也按原目录保留。
- iOS 基础源：[Seqra-iOS-双端一致设计.penpot](seqra-ios-glass-2026-09-28/Seqra-iOS-双端一致设计.penpot)，可导入 Penpot。
- iOS 后续三轮修订：各目录保留 `native-objects.json`、`boards.json` 和预览；[最终四页原生快照](seqra-ios-sync-review-2026-09-28/saved-review.json)包含基础页及三轮修订，共 5,826 个对象，无外部媒体依赖。JSON 是原生结构备份，不是可直接从导入菜单打开的 `.penpot` 文件。
- 保留的 iOS `build_*.py` 是历史离线生成器，会重写所在目录的对象与画板文件；需要复用时先复制目录。Mac JavaScript 是历史插件步骤，依赖当时文件与对象标识，不是通用安装脚本。
- 各原有 `SHA256SUMS` 已按本次入库文件重算，排除仅本地保留的交付 ZIP 与中间快照。完整归档校验见 [ARCHIVE-SHA256SUMS](ARCHIVE-SHA256SUMS)，在仓库根目录执行 `shasum -a 256 -c design-previews/ARCHIVE-SHA256SUMS`。

## 历史与当前状态

原文中的“待确认”“未修改源码”“未合并”描述制作当日状态，现已由后续实现和主线提交接续。手机端子任务排序已移除；首页同步按钮已替换为连接状态，具体以最新同步修订和应用源码为准。Mac 画布后续已统一底色与卡片配色，早期“完全不改外观”的说明仅保留为决策历史。

[Mac 当前版本](../README.md) · [iOS 当前版本](https://github.com/pan1473011525-hue/seqra-ios) · [历史验收资料索引](../docs/verification/README.md)

## 清理与本地保留资料

2026-10-12 已按清单移除重复交付 ZIP、导入前/调整中快照、API 响应、联网保存与修补脚本和 Python 缓存。正式 `.penpot`、图片、离线生成器与最终原生对象均保留。

历史 revision-1 的 ZIP 含独有旧 PNG，继续本地保留；5 份原始交付校验清单和两张设计包回导验收截图也保留。精确忽略规则继续生效，防止会话中间文件再次误入库。

[清理记录](../docs/verification/Workspace-Cleanup-2026-10-12/README.md)列出执行范围和保护校验结果。Penpot `localhost` 链接和本机部署说明仅用于原制作环境；其他电脑请导入源文件，不依赖这些本地地址。
