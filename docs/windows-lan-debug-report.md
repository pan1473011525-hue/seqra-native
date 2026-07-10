# Windows LAN 服务启动诊断报告

报告日期：2026-07-10  
诊断基线：`10854227 fix(windows): align mobile pairing experience`  
范围：仅定位；未修改业务代码、同步协议、SQLite 或 Canvas。

## 1. 当前结论

### P0：已确认的打包资源路径错误

Tauri Windows release 构建已将 LAN 资源放入：

```text
<Seqra 安装目录>\resources\lan-server\
```

构建产物中已实际确认存在：

```text
release\resources\lan-server\node\node.exe
release\resources\lan-server\server\src\index.js
```

但当前 Rust 的 `lan_server_paths` 将 Tauri `resource_dir()` 后又追加了 `resources`：

```text
resource_dir()\resources\lan-server
```

在 Windows installer 中，`resource_dir()` 已是 `<安装目录>\resources`。因此实际查找的是不存在的：

```text
<安装目录>\resources\resources\lan-server
```

这会让“启动服务”返回“局域网服务资源不完整，请重新安装 Seqra”。它与手动输入 IP 无关，是当前最可能、且可由代码与产物直接确认的服务启动阻断原因。

### P1：网络发现失败时页面仍显示“正在获取”

`discover_local_network` 失败后会把错误保存到“服务器连接”状态；但“本机网络”卡片只要 `localNetwork` 为空，就固定显示“正在获取局域网地址…”。因此该文案不代表请求仍在运行，也可能代表 `ipconfig` 执行、解析或网卡过滤已经失败。

现有 Rust 仅通过 stderr 写出 `[SeqraLAN] Detected interfaces`，GUI 版 Windows 应用没有可供用户查看的控制台。当前版本无法从界面直接导出网卡列表，需要以下 Windows PowerShell 诊断。

### 已排除：Mac 的 3100 端口不会占用 Windows 的 3100

端口监听按主机隔离。Mac 与 Windows 即使处于同一 Wi-Fi，也可以各自监听 `0.0.0.0:3100`。只有 Windows 本机已有进程监听 3100 时，Windows Seqra 才会启动失败。

## 2. 网络发现逻辑审查

Windows 代码调用 `ipconfig`，从输出中选择：

1. 名称包含 `Wi-Fi`、`WiFi`、`Wireless`、`WLAN` 或 `无线` 的私网 IPv4。
2. 否则选择名称包含 `Ethernet` 或 `以太网` 的私网 IPv4。
3. 仅接受 `10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`。
4. 排除 loopback、VPN、utun、Docker、VMware、VirtualBox、Hyper-V、WSL、TAP/TUN、bridge 与 `169.254.x.x`。

潜在失败点：

- Wi-Fi 适配器在该 Windows 系统的名称不包含上述中英文关键词。
- `ipconfig` 输出编码或本地化形式不符合当前仅识别 `adapter` / `适配器` 和 `IPv4` 的解析条件。
- Wi-Fi 未启用、没有 IPv4，或拿到的仅是链路本地地址。

### Windows 实机命令：完整接口诊断

以普通 PowerShell 运行：

```powershell
Get-NetAdapter -IncludeHidden |
  Select-Object Name, InterfaceDescription, Status, MacAddress, ifIndex |
  Format-Table -AutoSize

Get-NetIPAddress -AddressFamily IPv4 |
  Sort-Object InterfaceIndex |
  Select-Object InterfaceAlias, InterfaceIndex, IPAddress, PrefixOrigin, AddressState |
  Format-Table -AutoSize

ipconfig /all
```

期望看到类似：

```text
Name: Wi-Fi
Status: Up
IPAddress: 192.168.x.x
```

诊断记录必须保留：适配器名称、IPv4、是否 Up，以及 VPN / Docker / 虚拟网卡名称。请勿把公网地址或完整 MAC 地址写入公开问题单。

## 3. 服务启动与监听诊断

### 静态结论

现有 LAN Server 的 `server/src/config.js` 将 `HOST` 固定为：

```text
0.0.0.0
```

启动命令也设置 `PORT=3100`。因此资源路径修正后，预期监听应为 `0.0.0.0:3100`，不是 `127.0.0.1:3100`。

### Windows 实机命令：端口与进程

先点击 Seqra 的“启动服务”，再在 PowerShell 运行：

```powershell
Get-NetTCPConnection -LocalPort 3100 -State Listen -ErrorAction SilentlyContinue |
  Select-Object LocalAddress, LocalPort, OwningProcess |
  Format-Table -AutoSize

Get-Process -Id (Get-NetTCPConnection -LocalPort 3100 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty OwningProcess)
```

判断：

| 结果 | 含义 | 后续 |
|---|---|---|
| 无监听记录 | 服务未启动；优先验证 P0 资源路径 | 修正资源路径后重新打包 |
| `0.0.0.0:3100`，进程为 `node` | 绑定正确 | 继续 health / 防火墙检查 |
| `127.0.0.1:3100` | 只绑定本机回环 | 检查打包的 `server/src/config.js` 是否被错误替换 |
| 3100 被非 Seqra/node 进程占用 | 本机端口冲突 | 停止占用进程或改由后续配置处理；不要改协议 |

## 4. Health URL 诊断

先从第 2 节拿到 Windows Wi-Fi IPv4，例如 `$ip = '192.168.3.174'`，然后运行：

```powershell
Invoke-WebRequest http://127.0.0.1:3100/health -UseBasicParsing
Invoke-WebRequest "http://$ip`:3100/health" -UseBasicParsing
```

预期两者都返回 JSON，且包含：

```json
{ "ok": true, "service": "seqra-lan-server" }
```

| 127.0.0.1 | 局域网 IP | 结论 |
|---|---|---|
| 失败 | 失败 | 服务未启动、资源路径错误、Node 运行时失败或端口冲突 |
| 成功 | 失败 | 监听绑定或 Windows 防火墙问题 |
| 成功 | 成功 | 服务与本机网络正常；继续 iPhone 访问测试 |

## 5. Windows 防火墙诊断

在以管理员身份打开的 PowerShell 执行：

```powershell
Get-NetFirewallProfile | Select-Object Name, Enabled, DefaultInboundAction

Get-NetFirewallRule -Enabled True -Direction Inbound |
  Where-Object { $_.DisplayName -match 'Seqra|node|Tauri' } |
  Select-Object DisplayName, Profile, Action, Enabled |
  Format-Table -AutoSize
```

如果本机 IP health 成功、但 iPhone 无法打开 `http://<Windows-IP>:3100/health`，临时增加仅限 Private profile 的诊断规则：

```powershell
New-NetFirewallRule -DisplayName 'Seqra LAN 3100 diagnostic' -Direction Inbound -Action Allow -Protocol TCP -LocalPort 3100 -Profile Private
```

测试后移除：

```powershell
Remove-NetFirewallRule -DisplayName 'Seqra LAN 3100 diagnostic'
```

不要开放 Public profile，也不要关闭整个 Windows 防火墙。

## 6. 需收集的 Windows 实机结果

| 检查项 | 需要记录的结果 |
|---|---|
| 网卡 | Wi-Fi 名称、私网 IPv4、状态是否 Up |
| 发现 | Seqra 页面显示的地址，或“服务器连接”行的实际错误 |
| 监听 | 3100 的 `LocalAddress` 与 `OwningProcess` |
| 回环 health | `127.0.0.1:3100/health` 成功/失败及响应 |
| 局域网 health | `http://<Windows-IP>:3100/health` 成功/失败及响应 |
| iPhone | 同 Wi-Fi Safari 访问局域网 health 的结果 |
| 防火墙 | Private profile 是否启用，以及临时规则前后的差异 |

## 7. 建议修复顺序

1. **先修 P0 资源目录拼接错误**，重新构建 installer。
2. 在 Windows 上执行第 2 至 4 节，确认 Wi-Fi 地址被选择且 Node 监听 `0.0.0.0:3100`。
3. 只有本机 IP health 成功、iPhone 仍失败时，检查 Private firewall rule。
4. 若网卡名称或 `ipconfig` 格式确实不被识别，再单独修正解析与 UI 错误可见性；不要改同步 payload、Canvas、JSON 或 Server API。
