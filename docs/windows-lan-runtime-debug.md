# Windows LAN 运行时诊断报告

日期：2026-07-10  
App 版本：1.5.1-dev  
模式：`npm run tauri:dev`

---

## 发现的三个根因（按阻断顺序）

### P0 ✅ 已修复：ipconfig GBK 编码导致网络发现失败

**现象：**
```
[SeqraLAN] Detected interfaces:
unknown: 192.168.1.82 ignored: missing-adapter
Selected: none
```

**根因：** 中文 Windows 的 `ipconfig` 输出是 GBK 编码，`String::from_utf8_lossy` 按 UTF-8 解码导致 `适配器`/`无线`/`以太网` 等中文变成乱码，所有匹配逻辑静默失效。

**修复：** `local_network.rs:26` — 用 `cmd /C "chcp 65001 > nul && ipconfig"` 强制 UTF-8 输出。

```
修复后：
Wireless LAN adapter WLAN: 192.168.1.82 priority: wifi
Selected: Wireless LAN adapter WLAN 192.168.1.82 priority: wifi  ✅
```

---

### P1 ✅ 已修复：better-sqlite3 NODE_MODULE_VERSION 不匹配

**现象：** node.exe spawn 成功后立即 crash：
```
Error: The module 'better_sqlite3.node' was compiled against a different Node.js version
NODE_MODULE_VERSION 137. This version of Node.js requires NODE_MODULE_VERSION 127.
```

**根因：** `prepare-lan-server-runtime.sh` 在构建时（macOS 交叉编译）会下载预编译的 v127 (Node v22) 版 better-sqlite3。但在 Windows 本机构建时，我们直接跑了 `npm ci`，它用系统的 Node v24 编译了 NODE_MODULE_VERSION 137 的版本，与绑定的 node.exe v22.14.0 不兼容。

**修复：** 下载 better-sqlite3 v11.10.0 的 Windows x64 Node v22 预编译版本，替换 `node_modules/better-sqlite3/build/Release/better_sqlite3.node`。

---

### P2 ⏳ 待验证：LAN Server 正常启动 + Health + 配对

网络发现和 node 启动均已修复，下一步验证：
1. 点击「启动服务」→ 服务状态显示"运行中"
2. `http://127.0.0.1:3100/health` 返回 `{"ok":true}`
3. 生成配对码 → iPhone 扫描

---

## 已添加的诊断日志

### Rust (`lib.rs`)

```
[LAN] start requested
[SeqraLAN] resource_dir: <path>
[SeqraLAN] LAN server path: <path>
[SeqraLAN] node.exe: <path> exists=true/false
[SeqraLAN] server entry: <path> exists=true/false
[LAN] spawning node.exe
[LAN]   node path    : <path>
[LAN]   working dir  : <path>
[LAN]   argument     : src/index.js
[LAN]   PORT=3100 HOST=0.0.0.0
[LAN] node.exe spawned, pid=<pid>
```

spawn 失败时错误消息包含完整 OS 错误 + node path + cwd。

### 前端 (`SettingsPanel.tsx`)

错误通过 `console.error("[LAN] ...", error)` 输出到 DevTools，UI 显示 `启动失败: <详情>` / `刷新失败: <详情>`。

### 改动清单

| 文件 | 改动 |
|---|---|
| `local_network.rs:26` | `ipconfig` → `cmd /C "chcp 65001 > nul && ipconfig"` (GBK→UTF-8) |
| `lib.rs:526` | 新增 `resource_dir` 日志 |
| `lib.rs:569-583` | 新增 `[LAN] start requested` + Command 详情 + spawn error + pid 日志 |
| `SettingsPanel.tsx:148-150,168-171` | `console.error` + 错误消息加 `启动失败:` / `刷新失败:` 前缀 |
| `vite.config.ts` | 排除 `src-tauri/target/**` 防止 EBUSY |
| `resources/lan-server/server/node_modules/better-sqlite3/...` | 替换为 Node v22 兼容版本 |

---

## 系统信息

| 项目 | 值 |
|---|---|
| Windows 网卡 | Wireless LAN adapter WLAN |
| IP 地址 | 192.168.1.82 |
| ipconfig 语言 | 中文 (GBK) |
| LAN Server 路径 (dev) | `resources/lan-server/` |
