# Cross Platform Development Pitfalls

> 跨平台开发避雷清单 / 历史问题记录 / 架构约束补充  
> 最后更新：2026-07-11 · iOS pulled cache sync-source isolation

---

## 1. 数据目录与数据库路径

**问题：** Windows 客户端和 LAN Server 使用不同 SQLite 数据库。

| 组件 | 错误路径 | 正确路径 |
|---|---|---|
| Client (Rust) | — | `%APPDATA%/Seqra/seqra.sqlite` |
| Server (Node) | `$HOME/Library/Application Support/Seqra/` (macOS 路径) | `%APPDATA%/Seqra/seqra.sqlite` |

**根因：** `server/src/config.js` 硬编码了 macOS 的 `Library/Application Support` 路径，未做平台判断。

**规则：**
- 所有平台组件必须明确 Client DB / Server DB / Backup DB 数据源。
- 禁止将 macOS 路径直接复制到 Windows 代码。
- 必须使用平台适配路径（`process.platform` / `#[cfg(target_os)]`）。

---

## 2. 平台路径差异

| 平台 | 数据目录 |
|---|---|
| macOS | `~/Library/Application Support/` |
| Windows | `%APPDATA%`（Roaming）或 `%LOCALAPPDATA%`（Local） |
| Linux | `$XDG_DATA_HOME` 或 `~/.local/share/` |

**规则：** 永远不要写死平台路径；使用 `dirs` / `dirs_next` (Rust) 或 `process.env.APPDATA` + `os.homedir()` (Node)。

---

## 3. Tauri resource_dir 陷阱

**问题：** Windows NSIS installer 中 `resource_dir()` 返回的已是 `<安装目录>\resources`，旧代码又拼接了 `resources` → 查找不存在的 `resources\resources\lan-server`。

```rust
// 错误
let root = resource_dir().join("resources").join("lan-server");

// 正确
let root = resource_dir.join("lan-server");
```

**规则：** 使用 `resource_dir()` 后不要再追加 `resources`；先用 `eprintln!` 打印实际路径确认。

---

## 4. Windows 网络发现差异

| 平台 | 网卡获取方式 | 适配器名称示例 |
|---|---|---|
| macOS | `ifconfig en0` | `en0` |
| Windows | `ipconfig` | `Wireless LAN adapter WLAN` / `以太网适配器 以太网` |

**Windows 规则：**
1. WiFi 优先（`Wi-Fi` / `WLAN` / `无线`）
2. Ethernet 备用
3. 排除 VPN / Docker / VMware / VirtualBox / Hyper-V / WSL / TAP / bridge
4. 排除 `169.254.x.x`（链路本地）
5. 仅接受 `10.0.0.0/8` / `172.16.0.0/12` / `192.168.0.0/16`

---

## 5. Windows 编码问题 (GBK)

**问题：** 中文 Windows 的 `ipconfig` 输出是 **GBK** 编码，`String::from_utf8_lossy()` 会损坏中文字符（`适配器` / `无线` / `以太网` → 乱码），导致所有中文字符匹配静默失效。

**修复：**
```rust
// 强制 ipconfig 输出 UTF-8
Command::new("cmd")
    .args(["/C", "chcp 65001 > nul && ipconfig"])
```

**规则：** Windows 命令行工具输出默认 GBK；要么 `chcp 65001` 强制 UTF-8，要么用 encoding 库转换。

---

## 6. Client / Server 数据源隔离排查

**问题：** UI 显示任务但 Server 查询为空。

**排查顺序（固定）：**
1. Client DB → `%APPDATA%/Seqra/seqra.sqlite`
2. Server DB → 同上（统一后）
3. Backup DB → `%APPDATA%/Seqra/backups/`

**规则：** 不要跳过数据源直接修 UI；先确认两端读的是不是同一个文件。

---

## 7. 同步边界

**同步覆盖（进入 LAN payload）：**
- Task（CRUD + soft-delete）
- Module（增删改）
- Daily Placement（今日任务排序）

**本地独占（不进入同步）：**
- Canvas items + canvas-assets
- Theme / window settings / preferences
- Backup files
- Server meta (`server_meta` 表)

**规则：** Canvas 禁止进入 LAN 同步、JSON 导入导出、多端冲突解决。

---

## 8. syncStatus 能力边界

**pending 机制解决：** 本地修改追踪（`pending_create` / `pending_update` / `pending_delete` → push → `synced`）

**不解决：** 设备间缺失数据补齐。多设备同时离线编辑后，一方 push 的数据不会自动出现在另一方。

**未来需要：** device reconciliation 机制。

---

## 9. UI 统计口径

**问题：** 模块数量显示 = 实际任务数 + 1。

**根因：** QuickView 的 `filterQuickView` 默认分支返回 `task.status !== "已完成"`，「当前周期」视图走到了 default 分支，已完成任务被静默排除。

**修复：** 为「当前周期」增加显式 `return true`。

**规则：**
- 模块统计使用 `activeTasks`（`deletedAt == null`）
- 禁止使用 `visibleTasks`（受 QuickView / 搜索 / 日期范围影响）
- 统计源必须稳定，不受用户筛选干扰

---

## 10. Shell 滚动规则

**错误：** 整个 App 页面级滚动 → Sidebar 和 Toolbar 跟随内容上下移动。

**正确：**
- `html/body` → `height: 100vh; overflow: hidden`
- `.app-shell` → `height: 100vh; overflow: hidden`
- `.sidebar` → 固定，仅 `.modules-section` 内部 `overflow-y: auto`
- `.workspace` → flex column，header 固定，`.workspace-content` `overflow-y: auto`

详见 `docs/windows-tauri-development-spec.md` §15。

---

## 11. Canvas 规则

**Canvas 语义：** Task Creative Board — 任务关联的本地创作画布，用于图片、文字、灵感草稿和临时排版。

**允许：**
- SQLite 本地保存
- `canvas-assets/` 本地素材管理
- 本地 SQLite Backup 恢复

**禁止：**
- Canvas item 上传 Server
- Canvas Sync API
- Canvas assets 加入 LAN payload
- Canvas 加入 JSON 导入导出
- Canvas 加入多端冲突解决

---

## 12. 二维码生成与 CORS

**问题：** 前端 `fetch` 从 `origin: http://127.0.0.1:1420` 访问 `http://127.0.0.1:3100`（不同端口=跨域），被浏览器 CORS 拦截。

**修复：** Server 添加 `Access-Control-Allow-Origin: *` + OPTIONS preflight 处理。

**规则：**
- Tauri WebView 与 LAN Server 不同端口时必加 CORS 头
- QR payload 使用**局域网 IP**（供手机扫描），API 调用使用 `127.0.0.1`（绕过防火墙）
- 健康检查使用 `127.0.0.1`（避免 Windows Firewall 拦截本机 LAN IP 自连）

---

## 13. Windows 发布注意事项

- Windows 图标缓存顽固；测试必须确认 Installer / Portable / PE 资源三项都用新版图标。
- `cargo build --release` 后检查 `resources/` 目录是否包含完整的 `lan-server/` 运行时。
- `npm run tauri:build`（非 `cargo xwin build`）产出正式的 NSIS installer。
- 首次启动时 Windows Defender 可能拦截；需在安装说明中提示。

---

## 14. 调试原则

**固定排查顺序：**
1. 数据源（两者是否同一文件？）→ `SELECT COUNT(*) FROM tasks`
2. 日志（Rust `eprintln!` → Tauri console / 前端 `console.log` → DevTools）
3. 接口（`curl http://127.0.0.1:3100/health` / DevTools Network tab）
4. UI（最后才看前端渲染）

**规则：** 不要直接修改 UI 掩盖数据问题。

---

## 15. Windows LAN Server 启动排查

**固定检查顺序：**

1. 资源路径：`resource_dir` + `lan-server` 是否正确
2. `node.exe` 是否存在
3. `server/src/index.js` 是否存在
4. `better-sqlite3.node` 是否匹配 Node 版本（`NODE_MODULE_VERSION`）
5. 端口：`netstat -ano | findstr :3100`
6. 防火墙：Private profile inbound rule
7. CORS：Server 是否返回 `Access-Control-Allow-Origin`

---

## 16. 移动端 pulled cache 必须绑定同步源

**问题：** iPhone 先从 Mac 拉取任务，再切换配对到 Windows 后，旧 `pulledVisibleTasks` 缓存继续参与移动端列表合并，可能让已删除任务重新显示。

**根因：** 移动端展示缓存属于某一个 LAN Server 会话的远端快照；如果缓存 key 不包含 `serverURL`，不同电脑/Server 会话会复用同一份 pulled cache。

**规则：**
- **移动端缓存必须绑定同步源，禁止不同 Server 会话复用 pulled cache。**
- `pulledVisibleTasks` / `pulledDeletedTasks` / Android 最近拉取快照等展示缓存，key 必须包含当前 `serverURL` 或等价 sync source id。
- 切换配对目标时，只切换对应 namespace 的展示缓存；不得把 Mac 会话缓存继续用于 Windows 会话。
- 本地 `deletedAt` 与 pending delete tombstone 必须优先于 pulled visible cache，避免旧远端快照复活已删除任务。

---

## Incident Timeline

| 时间 | 问题 | 原因 | 修复 |
|---|---|---|---|
| 2026-07-11 | iOS 已删除任务重新出现 | pulled cache 未绑定 Server 会话，旧 visible 快照参与新配对目标展示 | iOS pulled cache 按 `serverURL` namespace，activeTasks 过滤本地 deleted / pending deleted |
| 2026-07-10 | LAN 无法启动 | `resource_dir()` 重复拼接 `resources` | `lan_server_paths()` 直接 `join("lan-server")` |
| 2026-07-10 | 网络发现失败 | `ipconfig` GBK 编码导致中文乱码 | `chcp 65001` 强制 UTF-8 |
| 2026-07-10 | 模块数量 +1 | `filterQuickView` 默认排除已完成 | 为「当前周期」增加 `return true` |
| 2026-07-10 | 二维码生成失败 | CORS + 本机 LAN IP 被防火墙拦截 | CORS 头 + API 调用改用 127.0.0.1 |
| 2026-07-10 | Windows 同步异常 | Client/Server SQLite 路径分裂 | `config.js` 平台判断 → `%APPDATA%` |
| 2026-07-10 | better-sqlite3 崩溃 | 系统 Node v24 编译，绑定 Node v22 运行 | 预编译 v22 版本替换 |
| 2026-07-10 | 整体页面滚动 | Body/AppShell 无 fixed height | Shell 固定布局 §15 规范 |
