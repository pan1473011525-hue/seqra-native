# Server Security Design: 小马排期 LAN Server

**状态：设计草案，尚未实现。**

当前 server 监听 `0.0.0.0:3100` 且无任何鉴权，只适合内网测试。在实现写入 API（POST/PUT/DELETE）前，必须先实施最小认证方案。

---

## 1. 当前风险

| 风险 | 说明 |
|------|------|
| 无鉴权 | 任何人只要在局域网内即可调用所有 API |
| 明文传输 | HTTP 无加密，token 和任务数据可被局域网嗅探 |
| 开放端口 | `0.0.0.0:3100` 监听所有网卡，公网端口转发可能导致外网访问 |

## 2. 最小 Token 鉴权方案

### 服务端

1. 服务端首次启动时生成 `server_token`，写入 `server_meta` 表：

```sql
INSERT INTO server_meta (key, value, updated_at)
VALUES ('server_token', '<random-64-char-hex>', '<now>')
ON CONFLICT(key) DO NOTHING;
```

2. 对所有非 `/health`、非 `/version` 的 API 端点，校验 `Authorization` header：

```
Authorization: Bearer <server_token>
```

3. token 不匹配 → 返回 `401 Unauthorized`：
```json
{ "ok": false, "error": { "code": "UNAUTHORIZED", "message": "Invalid token" } }
```

4. 不需要 cookie、session、JWT —— 保持极简。

### Mac App

1. 首次连接时，用户在 Mac App 中输入 server token（或从服务端管理员处获取）。
2. Mac App 将 token 保存到 macOS Keychain（不存 UserDefaults，不存 SQLite）。
3. 每次 API 请求附带 `Authorization: Bearer <token>` header。

## 3. Authorization Header 方案

| header | 示例 |
|------|------|
| `Authorization` | `Bearer a1b2c3d4e5f6...` |

- 所有 `POST/PUT/DELETE` 请求必须携带。
- `GET /health` 和 `GET /version` 不校验（方便监控）。
- `GET /api/v1/*` 只读端点初期可继续免鉴权，后续按需加上。

## 4. Windows 防火墙

```
New-NetFirewallRule -DisplayName "Xiaoma Planner LAN Server 3100" -Direction Inbound -Protocol TCP -LocalPort 3100 -Action Allow
```

- 只允许 TCP 3100。
- 不开放其他端口。
- 不启用 UPnP 端口转发。

## 5. 网络限制

- server 绑定 `0.0.0.0` 是为了支持局域网内多设备访问。
- **不要在路由器上做 3100 端口转发到公网。**
- 如果未来需要外网访问，必须加 HTTPS（TLS）+ 更完整的认证（JWT/OAuth）。

## 6. SQLite 安全

- `server/data/xiaoma-planner-server.sqlite` 只能由 Win 主机上的 Node 进程读写。
- **不要把数据库文件放到 Windows 共享目录让客户端直接访问。**
- Mac App 只通过 HTTP API 访问数据。
- 数据库文件权限：Windows 上限制为只有运行 Node 的用户可读写。

## 7. 实施时机

- 当前（Phase 3）：只读 API，无 token 校验 —— **可接受**。
- 下一阶段（Phase 4 写入 API 前）：**必须先实现 token 校验**。
- 多用户阶段：升级到更完整的认证 + 用户角色权限。

## 8. 环境变量（可选）

不把 token 写死在代码中，支持通过环境变量覆盖：

```bash
# Windows PowerShell
$env:SERVER_TOKEN="my-custom-token"; npm start
```

如果环境变量存在，使用环境变量值；否则使用 `server_meta` 中自动生成的 token。
