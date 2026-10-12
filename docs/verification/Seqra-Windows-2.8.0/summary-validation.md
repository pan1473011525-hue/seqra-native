# 工作总结追平验证

基线：Mac 2.8 的 `WorkSummaryService.swift`、`WorkSummaryViews.swift`、`DataPage.swift`，以及 Penpot full-suite 14、15、16、19 号画板。

已实现：数据概览与总结阅读面切换；DeepSeek / OpenAI / 自定义兼容接口模板；HTTPS 基础地址和模型验证；Windows 凭据管理器按接口地址保存密钥；仅发送一句文字的连接测试；本地摘要和智能总结；标准/精简；取消与重试；每次生成独立版本；编辑持久化、失败保留草稿并重试；历史搜索、周/月/季度筛选、打开编辑和删除版本。

事实边界：标题、备注、当前状态属于快照，只有任务的实际变化记录与开始/完成时间作为周期证据。缺少证据时明确记录不足，撤销和重开不计为已完成；禁止模型返回未提供的来源 ID。按 UTF-8 字节分组，每组45KB、最多16组，最终合并再次校验来源。

安全边界：密钥只从原生 Windows 凭据管理器读取，renderer 仅得到“是否已保存”状态。密钥不写入 SQLite、localStorage、任务同步或备份。总结配置及历史独立存储于本机 `Seqra/summary.sqlite`，与 Mac 的本机总结历史行为一致。所有模型请求经原生 HTTPS，拒绝重定向，限制请求、响应体及超时时间；测试不使用真实密钥或服务商接口。

验证结果：

- `node tests/summary-parity.mjs`：15项逻辑检查通过，覆盖周期边界、快照不足、重开/删除、来源校验、事实约束提示词、取消、分组和长度上限。
- `node tests/summary-browser.mjs`：19项隔离浏览器检查通过，结果见 `summary-browser-tests.json`。覆盖编辑与保存失败重试、模型设置与测试文本、版本保留、错误引用拒绝、取消后的迟到响应、历史搜索/打开/删除、离页取消、1040/1600宽度，以及只有一套 Shell / Header / Brand、无未捕获错误。
- `cargo test --manifest-path windows-tauri/tests/summary-harness/Cargo.toml --offline`：2项原生集成测试通过。覆盖 HTTPS 地址验证、SQLite 版本增删改/重复保护，以及本机临时 TLS 服务的成功响应、不可信证书拒绝、禁止重定向且未泄漏模拟凭据、401/429、截断/空/超大响应处理。
- `npm run build`：TypeScript 与 Vite 生产构建通过。
- 已目视核对保存的 `10-summary.png`、`11-summary-history.png`、`12-summary-settings.png`。总结正文完整展开，历史为左右列表和预览，设置和反馈在可读区域内。连续调整视口后等待两次 requestAnimationFrame 再截图，修正旧截图底部残留重复顶栏；真实 DOM 检查确认只有一套应用工作区，重拍截图已目检。

仍属于 Windows 实机验收：Windows 凭据管理器真实读写、WebView2 剪贴板与键盘/输入法，以及实际用户网络中的服务商连接。没有调用付费模型，不宣称模型服务商连通性已验证。
