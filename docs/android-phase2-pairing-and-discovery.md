# Android Phase 2.3 Pairing and Discovery

## Scope

本阶段只处理 Android 端 QR 配对、手工配对、已配对电脑配置管理、服务身份校验和局域网发现能力边界。Server、iOS、Windows、同步协议、数据库和任务 schema 未修改。

## Existing Contract

Android 复用现有 Server 配对协议：`POST /api/v1/pairing/generate` 生成 Seqra JSON QR payload，`POST /api/v1/pairing/verify` 使用六位 pairing code 注册 Android 设备。健康检查使用现有 `/health`，并校验 service 与 syncGuardVersion。

## QR Payload

二维码必须是 JSON，`app` 必须为 `Seqra`，`server` 必须为 HTTP/HTTPS 地址，`pairingCode` 必须为六位数字，`expiresAt`（如存在）必须是未来 ISO-8601 时间。未知协议版本、重复字段、超长 payload、凭据、fragment、query 和本机地址都会拒绝。

## QR Scanner

使用 CameraX Preview + ImageAnalysis 和 ML Kit QR barcode scanner。二维码在设备本地解析；不保存相机帧或扫码图片，不记录 payload、pairing code 或 token。没有 CAMERA 权限时提供权限入口和系统设置入口。

## Manual Pairing

手工输入地址与二维码走同一套 URL 校验和健康检查流程。输入地址不会立即保存为已连接配置，只有通过服务检查并完成用户确认后才写入 active profile。

## Candidate Verification

流程为：parse → validate → temporary candidate → `/health` → display candidate → user confirmation → `/pairing/verify`（QR payload）→ save profile → restore namespace cache → initial pull。任何一步失败都不会覆盖当前 active profile。

## Health Identity Validation

健康检查要求服务返回有效 Seqra service 和兼容的 syncGuardVersion。`serverId` 会作为 profile instance identity；没有 serverId 时使用规范化 server URL 作为稳定回退标识。

## Pairing Confirmation

设置页展示电脑名称（若 payload 提供）、server URL 和健康检查结果。确认按钮才会保存配置；取消只丢弃临时 candidate。

## Paired Server Profiles

DataStore 保存 `PairedServerProfile` 历史列表和一个 active profile id。切换 profile 只激活一个 profile，并按 server URL 恢复对应缓存。解除当前配对会清空 active URL/device id，但保留历史 profile、namespace cache 和 pending mutation queue。

## Server URL Isolation

任务、模块、今日排布快照和 DailyPlacement mutation queue 均按规范化 server URL 派生 key。切换电脑不会把一个电脑的缓存或 pending mutation 混入另一个电脑。

## Local Discovery

当前 Server 没有 mDNS/Bonjour/NSD advertisement contract。Android 不实施 `/24` 扫描、不猜测端口、不新增 Server 广播。设置页将能力明确标记为 `DISCOVERY SERVER ADVERTISEMENT BLOCKED`，待 Server 发布稳定 advertisement contract 后再接入 Android NSD。

## Permissions

仅新增 `android.permission.CAMERA`。网络仍使用现有 INTERNET 和 ACCESS_NETWORK_STATE。没有新增自动权限请求、首次启动弹窗或通知业务规则。

## Security Model

- 只接受 `http` / `https`。
- 拒绝 `file`、`content`、`javascript`、`intent`、凭据、query、fragment 和非法端口。
- 拒绝 `localhost`、`127.0.0.1`、`0.0.0.0`、`::1`。
- 允许合法局域网 IPv4、IPv6 和 hostname；HTTP 只作为局域网配对协议。
- payload 上限 4096 UTF-8 bytes。
- 不记录 QR 原文、pairing code 或设备 token。

## Connection State Integration

候选检查使用临时状态 `CHECKING` / `READY_FOR_CONFIRMATION` / `SAVING` / `REJECTED`，不改变现有已配对连接状态，直到用户确认成功。现有后台 health loop 和断线状态机继续负责 active profile。

## Initial Pull

确认保存后恢复目标 server namespace 的本地快照，随后调用既有 pull flow。初始拉取失败不会删除 profile，错误仍通过现有连接状态和反馈机制展示。

## Failure Handling

解析失败、过期、非 Seqra payload、服务不兼容、网络失败和 pairing verify 失败均安静留在当前设置流程，不写入 active profile，不清理历史配置。

## Tests

`PairingPayloadParserTest` 覆盖有效 QR、手工地址、hostname/IPv4/IPv6、协议版本、重复字段、超长 payload、过期、非法 scheme、凭据、fragment/query、本机地址和格式错误。`PairedServerProfileCodecTest` 覆盖 round-trip、空值、坏数据、顺序和可选字段。

## Device Test Checklist

本阶段代码完成后需在已连接 Android 设备验证：

- 扫码成功、过期码拒绝、错误二维码拒绝。
- 手工输入先验证、确认后保存。
- 取消确认不改变 active profile。
- 切换 profile 不混用缓存和 pending queue。
- 解除当前配对保留历史和缓存。
- 无 CAMERA 权限时不崩溃。
- 浅色/深色设置页均正常。

## Known Limitations

设备端到 Server 的真实 pairing verify 和 QR 相机回归需要设备上运行对应版本的桌面 Server；当前静态构建和单元测试不等价于跨端 E2E。

## Deferred Items

待 Server 发布 mDNS/NSD 广播契约后实现 Android NSD discovery；待真实跨端测试环境具备后补充 pairing verify、初始 pull 和 profile isolation 的 E2E 测试。
