# Context Index

## 当前入口文件

- `docs/ai/CURRENT_STATE.md`
- `docs/ai/NEXT_ACTIONS.md`
- `docs/ai/DECISIONS.md`
- `docs/ai/KNOWN_ISSUES.md`

## 历史归档

- `docs/archive/handoff-2026-07-01-before-ai-docs-restructure.md`：记录本次文档重构前的完整交接历史，包含 macOS 1.4.1、iOS 同步、打包、Task Canvas 和已知问题长记录。
- `docs/archive/changelog-2026-07-01-before-ai-docs-restructure.md`：记录本次文档重构前的完整变更日志，包含 1.4.1/iOS/sync/Task Canvas 等历史阶段变更。

## 仍在 docs 下的专题文档

- `docs/SYNC_DESIGN.md`：LAN sync 设计文档，部分状态可能早于当前实现，使用时需与代码核对。
- `docs/backup-restore.md`：备份与恢复说明。
- `docs/server-security.md`：server 安全说明。
- `docs/legacy-electron-and-widget.md`：早期 Electron / widget 相关历史说明。
- `docs/design/ios-flatglass-preview.svg`：iOS flatglass 视觉预览资产。

## 使用建议

后续 AI / Codex 接手项目时，优先读取：

1. `docs/ai/CURRENT_STATE.md`
2. `docs/ai/NEXT_ACTIONS.md`
3. `docs/ai/KNOWN_ISSUES.md`
4. `docs/ai/DECISIONS.md`

只有需要追溯历史时，再读取 `docs/archive/`。

如果任务涉及 iOS，必须额外注意：`ios/Seqra-iOS` 当前是嵌套独立 Git 仓库，根仓库不跟踪 iOS 源码，需要分别检查 Git 状态。

