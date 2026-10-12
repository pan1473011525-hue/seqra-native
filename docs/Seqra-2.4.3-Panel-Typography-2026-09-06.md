# Mac 2.4.3：右栏字号局部对齐

按用户要求，只修改 ContextPanelView 两处字号：任务名 18 → 13 pt，空间名 17 → 13 pt，与左栏导航主项的 13 pt 对齐。任务名原有 bold、空间名原有 semibold 保持不变。其余所有 `.font` 声明逐项对比未变；左栏、共享主题、正文字号、辅助信息、按钮、字体家族均未调整。

版本 2.4.3（243）；继续沿用 `codex/mac-core-reliability-20260905`，未提交、合并、推送。iOS 本轮不变。

已通过 Debug 构建与既有 Mac 回归。使用中文长标题检查完整页面渲染，右栏保持常驻，标题和左栏在同一字号尺度；保留原有字重与其余字号层级。截图为隔离测试样例。

[渲染截图](verification/Seqra-2.4.3-2026-09-06/context-panel-typography.png) · [测试日志](verification/Seqra-2.4.3-2026-09-06/mac-core-tests.log)

交付：`Mac 2.4.3 DMG`（本地交付产物，不纳入仓库）。Release 构建、镜像完整性、包内版本、arm64 架构及 ad-hoc 签名检查通过。SHA-256：`2773dd89054ff891862efc7b500ae4145bdba3ab2cb13e115730d53c1c448b5c`。
