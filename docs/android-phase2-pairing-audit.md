# Android Phase 2.3 Pairing Audit

分支：`feature/android-phase2`
基线：`9f22f0ff`
日期：2026-07-13

## Current Android Configuration

- 当前 Android 只保存一个 `server_url` 和 `device_id` 到 DataStore。
- Settings 支持手工输入 IP/端口、测试连接和保存地址。
- Phase 2.1 已通过 `/health` 验证 `ok/service/syncGuardVersion`，但手工保存仍未经过确认配对流程。
- 当前没有二维码解析、Camera 权限、扫码页面、paired profile 历史或 Android NSD discovery。

## iOS Pairing Behavior

iOS 参考实现位于：

- `ios/Seqra-iOS/Seqra-iOS/Scanner/QRScannerView.swift`
- `ios/Seqra-iOS/Seqra-iOS/Network/PairingService.swift`
- `ios/Seqra-iOS/Seqra-iOS/ContentView.swift`

iOS 使用本地 AVCapture QR scanner，解析后调用 Server `/api/v1/pairing/verify`，提交 `pairingCode/deviceName/platform`，成功后保存 `serverURL/deviceId`。二维码不是“已连接”凭据，Server verify 和后续 health 才是实际验证。

## Mac Pairing Capability

Mac 已通过 `ServerConnectionService.generatePairing(serverURL:)` 调用 `/api/v1/pairing/generate`，并在 Settings 生成二维码。Server URL 来自桌面当前配置。

## Windows Pairing Capability

Windows Tauri 的 `lanSyncService.generatePairing()` 已调用相同 `/api/v1/pairing/generate`，并保留 `pairingCode/serverUrl/qrPayload/expiresAt`。未发现 Windows mDNS/Bonjour 广播。

## Server Identity

Server `app.listen(PORT, HOST)` 使用 `HOST=0.0.0.0`、默认 `PORT=3100`。`/health` 返回：

- `ok`
- `service=seqra-lan-server`
- `version`
- `syncGuardVersion`
- `serverId`
- `schemaVersion`

Android 继续以 Phase 2.1 health identity 校验为最终可信判断。

## Existing QR Contract

现有 payload 是 JSON，不是 `seqra://` URI：

```json
{
  "app": "Seqra",
  "server": "http://192.168.1.93:3100",
  "pairingCode": "123456",
  "expiresAt": "2026-07-13T00:02:00.000Z"
}
```

二维码由 Server generate endpoint 产生，配对码在 Server 内存中保存 120 秒，verify 成功后一次性删除并注册设备。当前没有长期 token、instanceId 或 serverName 字段。

## Existing Discovery Contract

未发现 `_seqra._tcp.`、Bonjour、mDNS、Android NSD 或其他 Server 广播实现。Windows 的 local network service 只获取本机地址，不是服务发现。Android discovery 因缺少 Server advertisement 标记：

`DISCOVERY SERVER ADVERTISEMENT BLOCKED`

本阶段不修改 Server/Mac/Windows，也不扫描 `/24` 网段或暴力探测端口。

## Security Risks

- 二维码只传递 Server URL 和短期 pairing code，不代表已连接。
- Android 必须限制 payload 长度、JSON 字段、app/type、过期时间和 URL scheme。
- 只允许 `http/https`；拒绝 `file/content/javascript/intent`、用户名密码、fragment、空 host、非法端口。
- 拒绝 `localhost`、`127.0.0.1`、`0.0.0.0` 作为电脑地址；允许局域网 IPv4 和合法 hostname。
- 当前 LAN contract 使用明文 HTTP，不应暴露公网；不记录 QR payload、pairing code 或完整 query/token。
- 通过 `/health` 的 Seqra identity 和 sync guard 防止自动信任任意同网段 HTTP 服务。
- Camera 仅扫描 QR，本地处理，不保存图像、不上传图像。

## Proposed Android Flow

```text
QR/manual input
→ parse + URL validation
→ temporary candidate
→ /health identity check
→ user confirmation
→ /api/v1/pairing/verify (QR only)
→ save profile + active URL
→ ConnectionState IDLE/CHECKING
→ load URL namespace cache
→ initial Pull
```

验证失败不保存配置。已有 Server 时确认页明确提示将切换电脑；旧 Server cache 和 pending mutation 保留但不混入新 Server。

## Cross-platform Changes Required

- Android：可独立实现 parser、scanner、health verification、profile store、手工输入确认和 blocked discovery UI。
- Server/Mac/Windows：本阶段无需修改，现有 QR generate/verify contract 可直接复用。
- 若后续需要局域网自动发现，必须先由 Server/Mac/Windows 增加 `_seqra._tcp.` 广播，再由 Android 接入 NSD。

## Blockers

- QR pairing：无 blocker，已有协议。
- Manual verified pairing：无 blocker。
- Local discovery：`DISCOVERY SERVER ADVERTISEMENT BLOCKED`。
- 生产级认证 token/TLS：延期，不在本阶段自行引入。
