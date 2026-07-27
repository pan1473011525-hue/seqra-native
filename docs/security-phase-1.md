# Seqra Security Phase 1

## 已落地

- LAN server 阻断公网来源的明文 HTTP 请求。
- 非 localhost 的同步与数据接口要求已配对设备签名。
- 配对接口要求移动端上传设备公钥；旧的无公钥客户端会收到升级错误。
- iOS 使用 Keychain 保存 P-256 设备私钥，配对上传原始 P-256 公钥，后续请求使用 ECDSA-SHA256 签名。
- Android / Windows 暂不纳入本阶段，等 macOS + iOS 实测跑通后再同步协议改动。
- Mac 设置页显示同步安全状态，明确区分“接口认证已启用”和“本机数据库 SQLCipher 尚未接入”。

## 请求签名

客户端签名以下 canonical string：

```text
METHOD
/path?query
timestampMs
nonce
base64(sha256(rawBody))
```

请求头：

- `X-Seqra-Device-Id`
- `X-Seqra-Timestamp`
- `X-Seqra-Nonce`
- `X-Seqra-Signature`

服务端用 `devices.public_key` 验证签名。localhost 请求保留免签，用于桌面端管理本机 LAN server。

## SQLCipher 接入决策

推荐路径：

- Apple 端使用 SQLCipher 的 Apple XCFramework / Swift Package 方式接入，让 macOS 和 iOS 使用同一 SQLCipher 版本族。
- LAN server 不能继续用普通 `better-sqlite3` 打开加密库；需要替换为 SQLCipher 编译版 SQLite，或者改成由 macOS 原生进程代理数据库访问。
- 首选保持当前 Node LAN server 架构，但把 server SQLite binding 换成 SQLCipher 能力；这样对现有 HTTP sync 协议影响最小。
- 每台 Mac 都生成自己的本机 DB key，放入本机 Keychain。DB key 不通过 iPhone 或其他设备同步。
- 手机作为媒介把任务数据推送到另一台 Mac 时，只传业务数据和设备签名；目标 Mac 收到后再用自己的 DB key 写入自己的加密库。

多端同步边界：

```text
Mac A DB key 只保护 Mac A 本地库
Mac A -> iPhone：同步载荷 + 设备签名
iPhone 本地缓存：由 iOS 本机存储保护
iPhone -> Mac B：同步载荷 + 设备签名
Mac B DB key 只保护 Mac B 本地库
```

这保证了任一台电脑的数据库密钥泄露，不会直接解开其他电脑的数据库。

## 尚未完成：SQLCipher 落地

当前主数据库仍由 macOS Swift `SQLite3` 和 Node `better-sqlite3` 同时打开。SQLCipher 不能只在 Node 侧替换，否则 macOS app 会打不开同一个数据库文件。

真正启用 SQLCipher 需要同时完成：

- macOS 端 SQLite3 链接 SQLCipher 或等价加密 SQLite。
- Node LAN server 使用 SQLCipher 编译版 SQLite 包。
- 迁移现有明文 `seqra.sqlite` 到加密库。
- WAL/SHM/备份文件一起纳入加密或迁移策略。
- Keychain 保存 DB key，避免把数据库密钥写入 UserDefaults/env/plain config。

在这些完成前，健康检查会报告 `databaseEncryption: pending-sqlcipher`。
