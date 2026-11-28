# Windows 2.8 安全同步验证

2026-10-12；测试数据库、设备身份、证书均在临时目录生成，未读取或修改用户同步数据。

## 已完成

- 同步协议升级到共享服务的 v5；任务、空间、分支、子任务、删除标记、开始/完成时间、今日重点遵守同一服务契约。
- Windows 原生请求层在发送 HTTP 内容前核对 SHA-256 证书指纹；设备签名、私钥、本机实例 token 不进入 WebView。远端必须 HTTPS，重定向禁止，代理禁用；本机 token 只发往 127.0.0.1/localhost:3100 的固定桌面接口。
- Windows 设备私钥改由当前用户 DPAPI 保护，旧明文身份在首次读取时原位迁移，保持公钥/已配对身份。
- 本机服务实际等待两个监听端口就绪、PID 所有权匹配和健康检查成功；启动/停止串行化。3100 为本机授权接口，3101 为 TLS 局域网接口。
- 共享服务证书由 Node 内置 crypto 生成，新的 Windows 安装不依赖系统 openssl。服务器测试主动清空 PATH 验证此路径。
- 完整安全配对信息导入、6 位配对码、指纹验证、过期二维码、刷新、复制、设备列表与撤销授权。
- 今日重点使用持久化操作队列逐项重试/确认，不再用旧缓存覆盖整个日期；另一台设备新增的重点会保留。
- 推送结果不会修改 React 快照/撤销记录。冲突保留服务端完整记录；同内容可安全重建版本，不同内容保留本地待明确处理。
- 共享服务空间/分支编辑缺失版本号时也必须拒绝，防止绕过乐观锁。

## 验证结果

1. `node windows-tauri/tests/network-sync.mjs`：通过。覆盖安全地址、配对信息/过期/指纹校验、协议 5、不可变推送确认、冲突、等价内容的版本迁移、队列部分失败后的重试、保留别端重点与重排。
2. `PLAYWRIGHT_MODULE=... node windows-tauri/tests/network-ui.mjs`：6 项通过；1040 px 表单无横向溢出，工作区桥接后生成安全二维码、设备撤销确认、安全配对信息落库、原生指纹健康检查；0 个未捕获错误。截图 `10-secure-sync.png`，过程使用完全隔离的 Tauri mock。
3. `NODE_TEST_BINARY=$(command -v node) CARGO_TARGET_DIR=/private/tmp/seqra-network-validation-target cargo test --manifest-path windows-tauri/tests/network-harness/Cargo.toml --offline`：通过。直接引用生产 `identity.rs` 与 `secure_network.rs`：错误证书不会收到任何 HTTP 请求；正确证书连接成功；Node 验证 Rust 生成的 P-256 请求签名（含中文 JSON、百分号编码查询）；不跟随重定向；阻止明文远端、0.0.0.0、错误本机端口和带账号地址。
4. `cargo xwin check --target x86_64-pc-windows-msvc --offline`：通过，覆盖 Windows DPAPI、启动逻辑和原生 TLS 目标编译。
5. `server/` 的 `verify:v2-sync`、`verify:v2-migration`、`verify:v2-security`、`verify:v2-transport`：全部通过。`sync` 用例预期打印一次旧协议拒绝错误后通过。
6. `npm audit --omit=dev --json`（`server/`）：0 项已知漏洞；升级后的 Express 依赖树含已修复的 proxy-addr/qs。

## 追加 store 与凭据复核

- `tests/sync-store-browser.mjs`：真实 React AppProvider/store 下 16 项通过。覆盖 SQLite 服务器身份切换事务、旧版重点重建操作队列、丢弃旧服务器删除意图、内容相同的版本重建、保留待同步修改、部分成功/失败不丢确认、采用服务端/保留本机的版本处理，以及延迟拉取期间的独立字段编辑。本机同步失败时没有生成可用二维码，已有服务的二维码刷新也不能绕过同步检查；同步忙时不会将被跳过的调用当作成功。使用完全隔离的原生和服务端 mock。
- 模型 HTTPS harness 增加和正式应用一致的 `rustls/ring` 特性，与 reqwest 的 AWS-LC 同时启用；模型 HTTPS、拒绝不可信证书、禁止重定向、错误响应与历史存储测试均通过。reqwest 0.13.4 自身通过显式 `builder_with_provider` 选择 AWS-LC；固定证书客户端显式选择 ring，因此未依赖 rustls 的模糊全局默认选择。
- 复核模型密钥按照规范化后的完整 HTTPS endpoint 隔离储存；编辑 endpoint 清空输入中的密钥；原生服务不把密钥返回 renderer。两个传输均禁止重定向，模型错误不回传服务端原始正文或请求凭据。

## 仍属于 Windows 实机验收

Windows 防火墙首次联网提示、真实网卡发现、DPAPI 在真实用户账户下持久化/迁移，以及手机与 Windows 的真实局域网配对。原生 TLS 测试在 macOS 主机运行同一 Rust 协议代码；Windows 分支已经交叉编译，未冒充 Windows 执行结果。
