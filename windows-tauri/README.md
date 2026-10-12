# 序格 Windows 客户端

基于桌面主线 `250b312` 的独立开发分支，目标是将 macOS 2.8.0 的同一产品体验带到 Windows。当前为**测试候选版，尚未完整追平或完成 Windows 实机验收**。

采用 Tauri 2 / React / TypeScript / Rust / SQLite。真实业务数据经过 Repository 和 Tauri 命令存入本机 SQLite，不提供 localStorage 业务数据兜底。

## 当前开发结果

- 按已确认 Penpot 稿及 Mac 主线实现两栏工作区、200px侧栏、今日重点卡、日期直选、继承重点、六主题和紧凑排版。
- 任务详情在整个窗口中央以720×400展示，子任务与备注独立滚动；提供备注保存、子任务编辑/排序/删除、完成确认、工作文件夹和回收站入口。
- 保留周期、任务、空间画布、数据、回收站和备份路径；新增任务审阅、跨期及截止日筛选。
- 保存失败保留任务草稿；连续任务修改排队写入；父任务移动同步更新子任务归属。
- 备份恢复先校验并创建安全快照，再通过SQLite备份API恢复；保留数量传给后端。
- Ctrl+N新建、Ctrl+F搜索、Ctrl+,设置、Ctrl+Z撤销、Ctrl+Shift+Z或Ctrl+Y重做。编辑文本时保留文本控件撤销。
- Windows原生窗口边框、系统字体、系统文件选择器、资源管理器和NSIS安装器。

## 尚未完成

智能总结的模型设置/调用/历史、跟随子任务进度、部分窗口偏好仍需移植；当前数据页的汇报是本地文本汇总。现有LAN连接实现尚未与Mac新版HTTPS/设备管理完整联调，依赖审计发现共享服务历史依赖问题，不能视为正式发布就绪。

[完整对齐记录](../docs/windows-2.8-desktop-parity.md) · [验收与交付](../docs/verification/Seqra-Windows-2.8.0/README.md)

## 开发与检查

```sh
npm ci
npm run dev
npm run build
# macOS上检查Windows Rust目标（已安装cargo-xwin/MSVC SDK）：
cargo xwin check --manifest-path src-tauri/Cargo.toml --target x86_64-pc-windows-msvc
# Windows安装器与包含内置服务的便携ZIP：
npm run dist:win:mac-cross
```

安装器和便携ZIP输出到项目根`安装包/`。单独复制exe不包含局域网服务运行库，分发使用安装器或完整ZIP。

浏览器测试需要Chrome及Playwright，可通过`PLAYWRIGHT_MODULE`指定已有模块路径。测试只注入内存中的虚构Tauri命令实现，不能替代Windows实机与SQLite联调。

```sh
PLAYWRIGHT_MODULE=/absolute/path/to/playwright npm run test:desktop
cargo test --manifest-path tests/storage-harness/Cargo.toml
```

SQLite验证直接编译生产存储代码，在临时APPDATA目录中测试损坏备份拒绝、恢复及安全快照，不读写用户数据库。
