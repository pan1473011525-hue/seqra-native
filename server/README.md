# 小马排期 LAN Server

轻量局域网服务端骨架，用于后续多用户协同和同步。

## 安装依赖

```bash
cd server
npm install
```

## 启动

开发模式（文件变更自动重启）：

```bash
npm run dev
```

生产模式：

```bash
npm start
```

默认端口 `3100`，可通过环境变量修改：

```bash
# Windows PowerShell
$env:PORT=4000; npm start

# macOS / Linux
PORT=4000 npm start
```

## 本机测试

```bash
curl http://127.0.0.1:3100/health
curl http://127.0.0.1:3100/version
```

## 局域网访问

### 1. 查看本机 IP

**Windows：**

```powershell
ipconfig
```

找到 `IPv4 地址`，通常是 `192.168.x.x`。

**macOS / Linux：**

```bash
ifconfig | grep "inet "
```

### 2. 从其他设备访问

```bash
curl http://<本机IP>:3100/health
```

例如：

```bash
curl http://192.168.1.100:3100/health
```

### 3. Windows 防火墙

Windows 防火墙默认会拦截 Node.js。需要手动放行：

1. 打开「Windows 防火墙」
2. 「允许应用或功能通过 Windows Defender 防火墙」
3. 点击「更改设置」，再点击「允许其他应用」
4. 浏览并添加 `node.exe`
5. 勾选「专用」和「公用」

或者直接放行端口 3100：

```powershell
netsh advfirewall firewall add rule name="小马排期 LAN Server" dir=in action=allow protocol=TCP localport=3100
```

## 数据库

服务端数据库路径：

```
server/data/xiaoma-planner-server.sqlite
```

### Schema (v2)

| 表名 | 说明 |
|------|------|
| `server_meta` | 服务端元数据（schema_version, server_id, created_at） |
| `users` | 用户（role: member/admin/owner，登录预留） |
| `projects` | 项目 |
| `project_members` | 项目成员 |
| `modules` | 模块 |
| `tasks` | 任务（字段对标 Mac 本地 tasks 表） |
| `sync_events` | 同步事件日志（预留） |
| `devices` | 设备注册（预留） |

### 默认数据

首次启动自动写入：

- **用户**：`local_user`（display_name: 我, role: owner）
- **模块**：内容生产、客户交付、运营管理、效率工具、其他
- **server_meta**：schema_version=2、server_id=`<UUID>`、created_at

所有初始化操作均为幂等，重复启动不会覆盖已有数据。

## API

| 方法 | 路径 | 说明 |
|------|------|------|
| GET  | `/health` | 健康检查 |
| GET  | `/version` | 版本信息 |
| GET  | `/api/v1/bootstrap` | 启动信息（服务端元数据 + 统计） |
| GET  | `/api/v1/users` | 用户列表（不含 password_hash） |
| GET  | `/api/v1/modules` | 模块列表 |
| GET  | `/api/v1/projects` | 项目列表 |
| GET  | `/api/v1/tasks` | 任务列表（支持 query 过滤） |

### 任务过滤参数

| 参数 | 类型 | 说明 |
|------|------|------|
| `includeDeleted` | `0`/`1` | 包含已删除任务 |
| `ownerId` | string | 按负责人过滤 |
| `projectId` | string | 按项目过滤 |
| `updatedSince` | ISO 日期 | 按更新时间过滤 |

示例：

```bash
curl "http://127.0.0.1:3100/api/v1/tasks?ownerId=local_user&includeDeleted=1"
```

### 响应格式

成功：

```json
{ "ok": true, "data": [...] }
```

列表：

```json
{ "ok": true, "data": [...], "count": 5 }
```

错误：

```json
{ "ok": false, "error": { "code": "INVALID_QUERY_PARAM", "message": "..." } }
```

## Windows 部署指南

目标主机：`10.100.11.86`

### 推荐目录结构

```
D:\帝王洁具（品牌部）\xiaoma-planner-server\
  server\              ← 本目录（package.json 所在）
  data\                ← SQLite 数据库（自动创建）
  logs\                ← 日志（预留）
  backups\             ← 备份（预留）
```

### 部署步骤

1. **安装 Node.js LTS**（如未安装）
   从 https://nodejs.org 下载并安装

2. **复制 server 目录到 Win 主机**
   将整个 `server/` 目录复制到目标目录

3. **安装依赖**
   ```powershell
   cd D:\帝王洁具（品牌部）\xiaoma-planner-server\server
   npm install
   ```

4. **启动服务**
   ```powershell
   npm start
   ```
   或使用脚本：
   ```powershell
   .\scripts\start-server.ps1
   ```

5. **验证本机**
   浏览器打开：
   ```
   http://127.0.0.1:3100/health
   ```
   或：
   ```powershell
   node scripts\check-health.js
   ```

6. **从 Mac 验证**
   ```bash
   curl http://10.100.11.86:3100/health
   ```

### Windows 防火墙

**方式 A — 放行端口 3100：**

```powershell
New-NetFirewallRule -DisplayName "Xiaoma Planner LAN Server 3100" -Direction Inbound -Protocol TCP -LocalPort 3100 -Action Allow
```

**方式 B — 放行 Node.js：**

1. 打开「Windows 防火墙」→「允许应用通过防火墙」
2. 添加 `node.exe`
3. 勾选「专用」和「公用」

### 健康检查脚本

```bash
# 本机
node scripts/check-health.js

# 远程（从 Mac 或本机测试局域网地址）
SERVER_URL=http://10.100.11.86:3100 node scripts/check-health.js
```

### 安全注意事项

- SQLite 数据库只能由 Win 主机上的 Node 服务读写。
- Mac App 只能通过 HTTP API 访问服务端（`http://10.100.11.86:3100`）。
- 不要从 Mac 直接访问 `\\10.100.11.86\帝王洁具（品牌部）` 共享目录里的 SQLite 文件。
- 不要将 Windows 账号密码写入任何代码或配置文件。
- 当前阶段只验证连接，不做任务同步。
