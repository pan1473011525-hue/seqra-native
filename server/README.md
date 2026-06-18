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

首次启动自动创建 `server_meta` 表，写入：

- `schema_version` — 数据库 schema 版本号
- `server_id` — 服务端 UUID
- `created_at` — 创建时间

## API

| 方法 | 路径 | 说明 |
|------|------|------|
| GET  | `/health` | 健康检查 |
| GET  | `/version` | 版本信息 |
