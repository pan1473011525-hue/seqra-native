# 模型与备份设置回归

验证日期：2026-10-12。使用当前 Windows Tauri renderer、Chromium 和虚构的原生命令夹具；没有读取用户数据库、调用外部模型或访问真实凭据库。

`windows-tauri/tests/model-backup-settings-browser.mjs` 的 30 项断言通过，浏览器未捕获错误为 0。机器结果见 [model-backup-settings-tests.json](model-backup-settings-tests.json)。

模型设置覆盖 DeepSeek / OpenAI / 自定义分段模板、端点与模型实际传参、切换模板清除未保存密钥、关闭重开读取已保存配置、留空密钥只保留该端点已有凭据，以及连接测试只发送固定测试句。输入采用密码框；保存后输入清空，已有凭据只返回有无状态，localStorage / sessionStorage 中没有测试密钥。此处模拟原生凭据接口，不把 fixture 中的端点隔离行为当作真实 Windows 凭据管理器验收。

数据备份覆盖数据/备份目录的不同原生命令参数、1/60 边界、步进器持久化、手动备份传入 7 份及自动备份传入更新后的 8 份、保存期间禁止并发操作、刷新最近备份时间，以及过滤旧格式备份。取消恢复不调用原生恢复；模拟校验失败保留原任务并允许重试；成功重试后重新加载仓库，返回任务页显示恢复后的虚构任务。读取列表失败可在当前页面直接重试。

两页均以 1040 / 1248px 宽、760px 高保存截图，检查容器和控件无横向溢出；模型名称/密钥保持双列。已直接打开目检下列文件：

- [模型设置 1248](16-model-settings-page.png) · [模型设置 1040](16-model-settings-page-1040.png)
- [数据备份 1248](17-backup-settings.png) · [数据备份 1040](17-backup-settings-1040.png)

模型分段选中为白色，设置分类、字段、操作按钮和备份列表可见；设置页顶栏不显示任务搜索和新建按钮。数据备份页面下部的关于信息沿页面正常纵向滚动，不属于横向布局溢出。

复现：在 `windows-tauri/` 启动 `npm run dev` 后，另一个终端运行 `node tests/model-backup-settings-browser.mjs`；如使用已有 Playwright，可设置 `PLAYWRIGHT_MODULE=/absolute/path/to/playwright`。默认入口为本机 1420 端口，支持 `SEQRA_TEST_URL` 和 `SEQRA_TEST_OUTPUT`。

真实 Explorer 打开、Windows 凭据库、SQLite 文件恢复和服务商账号连通性不属于本浏览器夹具的证明范围；SQLite 原生恢复另有 storage harness，操作系统集成仍需 Windows 实机。
