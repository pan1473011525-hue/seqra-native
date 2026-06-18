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
