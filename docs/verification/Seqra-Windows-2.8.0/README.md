# 序格 Windows 2.8.0 · 首轮对齐验收

日期：2026-10-12。基线：`main@250b312`。分支：`codex/windows-2.8-desktop-parity`。状态：**可运行候选版，完整Mac功能追平未完成，未合并主线**。

## 设计与实现

依据Mac 2.8.0主线和已确认Penpot 41画板设计：两栏工作区、200px侧栏、米纸/陶橙、六种主题、紧凑今日卡片及居中720×400详情。保留Windows系统窗口边框和文件选择器，Ctrl快捷键映射至相同操作。空间画布结构、缩放、平移和小地图保留，连线使用SVG自身坐标系。

[浏览9张界面截图](index.html)。截图使用Chrome和内存Tauri命令模拟，数据均为虚构；不是Windows实机截图，也不能证明所有系统集成功能可用。

## 已执行验证

| 项目 | 结果 | 证据 |
| --- | --- | --- |
| TypeScript / Vite生产构建 | 通过，保留原有混合静态/动态import警告 | frontend-build.log |
| Windows x86_64 Rust检查 | 通过 | windows-check.log |
| Windows Tauri release / NSIS | 见最终构建日志及包校验清单 | windows-build.log、package-verification.json |
| 浏览器交互回归 | 22项通过、0个未捕获异常 | browser-tests.json |
| 详情几何 | 1040/1248/1600宽度下均为720×400、整个窗口居中 | browser-tests.json |
| 任务保存 | 备注保存、失败保留草稿、重试仅创建一条、连续编辑不互相覆盖 | browser-tests.json |
| 父子任务 | 主任务移出空间，全部子任务同次提交继承归属 | browser-tests.json |
| 键盘与焦点 | 文本撤销不触发应用历史，Escape关闭详情并返回来源 | browser-tests.json |
| 今日重点 | 保留已有顺序，继承前一天重点时去重 | browser-tests.json |
| SQLite生产存储代码 | 1个集成场景通过：损坏备份不改当前数据；恢复正确；恢复前安全快照保留原数据 | storage-tests.log |
| 源码边界 | Mac、iOS、共享server无改动；真实用户数据库未使用 | 分支diff |

测试命令与测试脚本入口见`windows-tauri/README.md`。SQL测试通过独立轻量Rust harness直接包含生产`v2_store.rs`，在临时APPDATA下运行。

## 发布边界

1. 未在Windows安装/升级/卸载或实际运行；WebView2、系统字体、DPI、窗口行为与资源管理器仍待实机验收。安装器尚未签名。
2. 智能总结模型、生成/取消/重试、总结历史、自动跟随子任务进度、部分窗口偏好尚未追平；当前数据页仍是本地文本汇总。
3. LAN设置保留旧能力，未完成Mac最新版HTTPS/TLS固定、设备管理及真机同步联调，不应据此认定手机连接已追平。
4. 打包时`npm audit`报告共享LAN服务`proxy-addr` critical（GHSA-jqcg-44mw-7w3h）及`qs` moderate；前端开发工具链另有3个high提示。此次未修改共享服务依赖，正式发布前需统一修复与回归。
5. 备份列表面向当前v2工作数据，恢复会拒绝损坏或不含当前必需结构的数据库；这不构成跨平台数据库文件互换承诺。
6. 本轮没有新增假模型按钮、假生成状态或演示数据业务兜底；未完成范围如实留在对齐记录。

[完整对齐与剩余清单](../../windows-2.8-desktop-parity.md)。下一轮应先补齐总结与窗口偏好，同时在Windows环境验证当前候选包，再完成新版安全配对与多端数据联调。

## 最终候选包

- 安装器：`安装包/Seqra-2.8.0-windows-installer.exe`，28,664,484字节。
- 完整便携包：`安装包/Seqra-2.8.0-windows-portable.zip`，45,585,979字节。
- ZIP CRC检查通过，992个文件，包含AMD64主程序、Windows Node、SQLite原生模块和共享服务源码。未发现SQLite数据库、server/data、PEM或私钥文件。
- 34个源码/配置文件与最终构建副本逐一SHA-256一致；前端dist与本地通过验证的构建一致。
- 安装器是NSIS的32位引导程序，包内应用为x64。未在Windows运行安装器，未做NSIS包内文件解压检查；不将PE头检查当作安装成功。
- 完整哈希与校验结果见`SHA256SUMS`及`package-verification.json`。
