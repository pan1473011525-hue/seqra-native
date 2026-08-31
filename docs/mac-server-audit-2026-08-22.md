# Seqra（序格）macOS 端 + LAN Server 审计报告

- 审计日期：2026-08-22
- 审计范围：`native-mac/`（SwiftUI 主应用，约 18k 行 Swift）、`native/`（遗留 Widget）、`server/`（Node.js LAN 同步服务，约 1.1k 行）、`scripts/`（构建/打包）、`docs/` 安全文档与 README/CHANGELOG
- 明确不审计：`ios/`、`seqra-ios/`、`android/`、`windows-tauri/`（仅在影响 Mac/server 时提及）
- 当前代码基线：HEAD `4143f2fa`，App 版本 2.2.3（`AppBrand.swift`），最新安装包 `序格-2.2.3-arm64.dmg`
- 方法：全量阅读核心源码（数据层、同步客户端、备份服务、设置页、服务端全部路由/中间件/安全模块），核对 `docs/security-phase-1.md` 设计与实际实现的差异，核对 git 历史定位回归引入点，核对打包脚本与安全开关。

---

## 1. 总体评价

**数据层质量高，同步安全架构存在结构性断裂。**

Mac 应用本地数据层（SQLite 仓库、迁移、备份/恢复、完整性触发器、同步状态机）明显经过认真设计，SQL 全参数化、事务回滚、触发器兜底、备份完整性校验齐全。服务端也做了公网阻断 + 设备签名等真实的安全工作。

但 2026-07-27 提交 `aeea9f1a "feat(security): require signed LAN pairing requests"` 在服务端引入了"非 localhost 请求必须带 P-256 设备签名"的强制守卫，而 **Mac 客户端没有同步获得签名能力**，且客户端固定通过"局域网 IP"而非 127.0.0.1 访问自己的服务。结果是：**该提交之后，Mac 应用自己的局域网同步功能（拉取/推送/今日重点/设备管理）全部 401 失败**——这正是设置页"立即同步"按钮的核心闭环。设计文档 `security-phase-1.md` 明确写了"localhost 请求保留免签，用于桌面端管理本机 LAN server"，实现却没有让桌面走 loopback，设计与实现脱节。

这是本次审计最重要的发现，详见 §3.1。

---

## 2. 问题总览

| 级别 | 问题 | 位置 |
|---|---|---|
| **P0** | Mac 客户端无签名能力 + 固定走 LAN IP → 同步功能整体被服务端安全守卫 401 阻断（功能回归） | `native-mac/Seqra/Data/ServerConnectionService.swift`、`SettingsView.swift`、`server/src/middleware/securityGuard.js` |
| **P1** | App 与 Server 共享同一个 SQLite 文件，两套互不知情的 schema 迁移/触发器/备份策略 | `AppBrand.swift` vs `server/src/config.js` |
| **P1** | 配对码 = `Math.random()` 6 位数字，无频率限制、无 IP 绑定，`/pairing/verify` 公开可达 → 可被局域网内暴力破解注册设备 | `server/src/routes/pairing.js` |
| **P1** | 数据库/备份/服务端库均为明文、默认 644 权限，多用户 Mac 上其他本地账户可读取工作数据（SQLCipher 为已知 pending） | `SQLiteDatabase.swift`、`server/src/config.js` |
| **P2** | 签名验证无 nonce 重放防护（5 分钟时间窗内可重放） | `server/src/security.js` |
| **P2** | 停止服务 = `kill` 端口 3100 上的任意进程；App 退出后 node 服务进程孤儿化 | `SettingsView.swift:839-880` |
| **P2** | Release 二进制内置开发机回退路径 `~/Documents/工作快速排期/server` 与 `~/.local/bin/node` | `SettingsView.swift:885-899` |
| **P2** | `express.json()` 默认 100kb body 上限 < 全量工作区推送 → 大库同步 413 | `server/src/index.js` |
| **P2** | 主线程执行全库迁移 + 全量备份（启动、"立即备份"按钮）→ UI 卡死风险 | `SeqraApp.swift:66-107`、`SettingsView.swift:608` |
| **P2** | `sync_events` 无限增长、每次变更落整行 JSON（含备注文本） | `server/src/schema.js`、`routes/sync.js` |
| **P2** | 空间/分支同步无乐观锁（DTO 恒发 `version: nil`），多端并发为后写覆盖 | `Data/DatabaseModels.swift`、`server/src/routes/sync.js` |
| **P3** | 版本漂移（App 2.2.3 / server 2.2.1 / README 2.1.5）；ad-hoc 签名 + `--deep`、无公证 | `package-native-mac.sh` 等 |
| **P3** | 死代码与测试缺口（`/api/v1/modules` 路由不存在、fetchChanges 未使用、Widget 遗留、测试仅 49 行） | 多处 |

---

## 3. P0 / P1 详细发现

### 3.1 【P0】Mac 客户端同步被自己的服务端安全守卫全面 401

**证据链：**

1. 服务端 `securityGuard.js`：非 loopback 请求必须携带 `X-Seqra-Device-Id` 并通过 P-256 ECDSA-SHA256 验签，否则 401。公开路径仅 4 个：`GET /health`、`GET /api/v1/bootstrap`、`POST /pairing/generate`、`POST /pairing/verify`。
2. Mac 客户端 `ServerConnectionService.syncPerform` 全链路只设置 `Content-Type` 一个请求头（grep 确认无任何 `X-Seqra-*` 头，无私钥/签名代码）。
3. `SettingsView.resolvedServerURL` 恒为 `http://<检测到的局域网IP>:3100`（`isPrivateLanIPv4` 明确排除 127.x/169.254.x），且 `ensureServerURL()` 在"启动服务/生成配对码/立即同步"时**无条件覆写**用户保存的 base URL 为该 LAN IP。
4. 服务端判定来源地址：连到 LAN IP 的请求 `remoteAddress` = 该 LAN IP → 私有非 loopback → 必须验签 → 401 `SEQRA_DEVICE_REQUIRED`。
5. git 核实：`aeea9f1a` 是 HEAD 祖先（已包含在 2.2.0 ~ 2.2.3 所有交付物中）。该提交改动了 server 与设置页文案，但没有给 `ServerConnectionService` 添加任何签名能力。
6. 设计文档自证：`docs/security-phase-1.md` 写明"localhost 请求保留免签，用于桌面端管理本机 LAN server"、"Android / Windows 暂不纳入本阶段，等 macOS + iOS 实测跑通后再同步协议改动"——**"macOS 实测跑通"从未发生**。

**实际影响（按设置页按钮逐个推演）：**

- "启动服务 / 停止服务 / 刷新服务"：正常（本地进程操作）。
- "生成配对码"：正常（公开路径），QR 正常弹出，状态灯变绿。
- "立即同步"：第一步 `fetchWorkspaceSnapshot`（`GET /api/v1/tasks?includeDeleted=1` 等）即 401 → 整个同步失败。错误文案被 `syncPerform` 包装成"无效的服务器地址: HTTP 401: …"，误导用户以为填错了地址。
- 后果：Mac 永远拉不到 iPhone 在 server 上的修改/删除；Mac 的修改永远推不上去；`/devices` 列表与"移除设备"同样 401。**设置页显示的绿色安全状态与真实同步能力严重不符。**
- 推论（不在本次审计范围，但同源）：Windows Tauri 端若存在同样的"无签名 + 非 loopback"组合，会有一模一样的问题。

**修复建议（二选一，推荐 a）：**

a. **桌面走 loopback**（符合原设计）：客户端内部区分两个 URL——"管理/同步自己的服务"用 `http://127.0.0.1:3100`，"配对 QR payload 中的 server 字段"用 LAN IP（iPhone 需要）。改动小，且 loopback 本来就是信任域。
b. **Mac 客户端补齐完整签名能力**：Keychain 存 P-256 私钥（仿 iOS），所有同步请求带 4 个 `X-Seqra-*` 头，Mac 自身也走配对注册。改动大，但能让 Mac 作为"远程客户端"连接其他机器的 server（未来多 Mac 场景需要）。
无论哪种，都应：把 401/403 的 `errorDescription` 文案改准确；加一条回归测试（mock server 验签中间件）。

---

### 3.2 【P1】App 与 Server 共享同一个 SQLite 文件，两套迁移/触发器/备份互不协调

**事实：**

- `AppBrand.supportDirectoryURL` = `~/Library/Application Support/Seqra`，文件名 `seqra.sqlite`。
- `server/src/config.js` 的 `DATA_DIR` = 同一路径，`DB_PATH` = 同一个 `seqra.sqlite`。
- 打包脚本把整个 `server/`（含 node）打进 app，运行时 `HOME` 指向当前用户 → **生产部署下两个进程打开同一个文件**。

**具体冲突：**

1. **双 schema 迁移引擎**：Mac 端 `SQLiteDatabase.createSchemaIfNeeded()`（v6，每次 open 都跑：补列、`repairTaskSpaceColumns`、触发器、`user_version=6`）；服务端 `initializeSchema`（v7：建表、`ALTER TABLE` 迁移、触发器、`VACUUM INTO` 备份）。两个引擎的建表定义不一致（如 Mac 的 `projects` 有 `color` 无 `version`，server 的 `users` 有 `role/password_hash`），靠"谁后跑谁补列"收敛，行为依赖启动顺序。
2. **触发器同名**：`seqra_tasks_validate_insert / validate_update` 两端都 `CREATE TRIGGER IF NOT EXISTS`，但**触发体不同**（server 版多了"模块必须属于任务 Space"的一致性校验，Mac v4 版没有）。先启动者胜出 → 约束强度不确定。
3. **锁竞争**：better-sqlite3 连接未设 `busy_timeout`（默认 0），server 启动时迁移事务若撞上 App 的写事务会直接 `SQLITE_BUSY` 异常 → 服务启动崩溃（App 每次 `persistTasks`、每日备份都在写）。
4. **备份目录混用**：server 的 `seqra-pre-schema-*.sqlite` 迁移备份写入 App 的 `backups/` 目录，文件名以 `seqra-` 开头 → 被 `SQLiteBackupService.backupKind` 识别为"自动备份"，出现在设置页列表，并计入 `keepLatest 14` 被剪枝。
5. **恢复流程（潜在）**：`restoreFromBackup` 会关闭连接、删除 WAL/SHM、替换主库文件。若此时 server 进程仍持有该文件，macOS 上 unlink 后 server 继续写"孤儿 inode"→ 数据分叉，下次同步还会把旧数据推回来。当前 UI 尚未暴露恢复入口（代码注释"reserved for a later phase"），属于**上线前必须处理的潜在雷**。

**修复建议：**

- 最小改动：server 的 `DATA_DIR` 改为独立目录（如 `~/Library/Application Support/Seqra-server`），与 App 库彻底解耦（这也是 `SYNC_DESIGN.md` 原意：两者是"两个数据源"）；`server/data` 里现存的 `seqra-server.sqlite` 命名正暗示原本就该独立。
- 若坚持共享单文件：统一为单一迁移引擎（server 只做只读代理）、触发器改独立命名、better-sqlite3 补 `busy_timeout`、恢复流程加"确认 server 已停止"前置检查。

---

### 3.3 【P1】配对码可被暴力破解，且配对后权限过大

- `generatePairingCode()` 用 `Math.floor(100000 + Math.random() * 900000)`：90 万种取值、非密码学随机、2 分钟有效、内存存储、**无频率限制、无来源 IP 绑定**，且 `/pairing/verify` 在免签公开路径内。同一网段内攻击者可以脚本化爆破注册设备。
- 注册成功后设备可：推送任意任务/空间内容（`userId` 完全由请求体自报）、对已存在任务做版本冲突校验内的覆写/删除墓碑、`DELETE /devices/:id` 移除**其他**已配对设备（已验签即可）。
- 签名验证另有 **nonce 重放缺口**：只校验时间戳 ±5 分钟，不存储/去重 nonce → 明文 HTTP 被嗅探的合法请求可在窗口内原样重放。

**修复建议：** 配对码改用 `crypto.randomInt`/`tokenHex(16)` 并显著提高熵；verify 增加每 IP 速率限制（如 5 次/分钟）与失败锁定；将 code 与发起 generate 的来源 IP 绑定；服务端维护短期 nonce LRU（5 分钟）拒绝重放；设备删除接口限制只能操作"本设备发起的配对"或要求确认。

---

### 3.4 【P1】本地数据明文 + 宽权限（已知 pending，但缺最低限度防护）

- App 库、备份、server 库全部明文 SQLite，默认 umask 下 644（其他账户可读）；`/health` 自报 `databaseEncryption: "pending-sqlcipher"`，`security-phase-1.md` 已有完整 SQLCipher 方案。
- 在 SQLCipher 落地之前，建议先做最低成本加固：打开库/备份后 `chmod 600`（主库、WAL、SHM、backups 目录内文件）；server 侧同理；文档中明确"多用户共享 Mac 不受支持"。
- 另注意：每次手动同步都会把**全量工作区（含已删除墓碑与全部备注正文）**以明文 HTTP 发往 server 并落盘 `sync_events`（整行 JSON），属于已设计内但值得在隐私说明中明示的行为。

---

## 4. P2 详细发现

### 4.1 服务端运营/容量

- `express.json()` 未设 `limit`（默认 100kb）。一次全量 `pushWorkspace` 携带数百条含备注任务很容易超限 → 413，同步整体失败。建议显式 `limit: '10mb'` 并对数组长度设上限（如 2000 条/请求，超出返回 413 提示分批）。
- `sync_events` 无保留策略：每次 create/update/delete 都 INSERT 一条且含实体整行 JSON，长期运行无限增长。建议按 30/90 天定期清理或上限裁剪。
- better-sqlite3 为同步 API：超大 push 批次会阻塞事件循环（局域网 DoS 面）。与上一条的批量上限一起解决。
- `GET /api/v1/spaces` 未过滤 `deleted_at`（同文件 `GET /projects` 有过滤）→ 空间列表包含已删空间。客户端合并逻辑按 `updatedAt` 覆盖，已删空间可能被"复活"显示依赖各页面自行过滤，建议服务端统一过滤或显式提供 `includeDeleted`。
- `PUT /api/v1/tasks/:id`：客户端**省略 version 即跳过冲突检查**（与 sync/push 强制要求不一致），loopback 调用方可借此强推后写。建议统一"修改必带 version"。
- CORS `*`、`X-Powered-By` 未禁：影响小，顺手清理。
- `GET /api/v1/sync/changes` 无分页/上限：`since=1970` 可一次拉全库。局域网可接受，建议加 `limit`。

### 4.2 Mac 应用进程管理

- `stopServer` 用 `lsof -tiTCP:3100` 找到**任意**监听该端口的 PID 后直接 `kill`（无确认、无归属校验）。用户其他程序若占用 3100 会被杀。建议：启动时记录自己的子进程 PID（`task.processIdentifier` 持久化到 pidfile），停止时只杀自己的 PID，端口被他人占用则提示。
- App 退出（点 X 选"关闭软件"）不会杀掉 node 子进程 → **孤儿 server 继续对局域网提供服务**；下次启动再点"启动服务"会因 EADDRINUSE 启动失败，需"刷新服务"先杀旧进程才能恢复。建议在 `applicationWillTerminate` 停止自启动的 server，或 server 侧加入"父进程心跳/会话令牌"自动退出机制。
- `startServer` 用 `Thread.sleep(1.5)` 后检查 `isRunning` 判断启动结果，属竞态判断；建议改为对 `/health` 做带超时的探测。

### 4.3 Release 二进制中的开发机回退

`SettingsView.syncServerDirectoryPath()` / `nodeExecutablePath()` 在 bundle 资源缺失时回退到 `~/Documents/工作快速排期/server` 与 `~/.local/bin/node`——**把开发者的目录名和开发习惯编译进了发布版**。真实用户机器上这意味着"尝试执行任意 Documents 目录下的 node 工程"。应改为：资源缺失时直接报错"同步服务资源不完整，请重新安装"。

### 4.4 主线程阻塞

- App 启动（`SeqraApp.init`）在主线程执行：打开库 → 全量 schema 迁移 → 每日全量备份（`sqlite3_backup` 整库拷贝）。库变大后启动明显卡顿。建议迁到后台 Task，UI 先出窗口。
- "立即备份"按钮、"备份目录"按钮在主线程新建 `SQLiteDatabase()` 连接（open 会跑整套迁移）+ 全量备份/仅为读一个路径。建议：备份服务独立于迁移流程（`open` 时跳过 migration 参数）；备份操作移入后台队列。
- 备份源连接的 5s busy_timeout 在服务端写库时可能不足且无重试；每日安全备份失败仅 NSLog，用户无感知（可接受，但建议 UI 上有一次性提示）。

---

## 5. P3 与工程卫生

- **版本漂移**：`AppBrand.version = 2.2.3`、server `VERSION = 2.2.1`、README"当前版本 2.1.5"、CHANGELOG 停留在 1.x 时代描述。三者应统一（至少 README/CHANGELOG 更新，server 版本号对齐）。真正的兼容性闸门是 `SYNC_GUARD_VERSION` 字符串（两端一致 ✓），建议把版本号收敛到单一来源。
- **签名/分发**：打包 `codesign --force --deep --sign -`（ad-hoc、`--deep` 已废弃）、无 Developer ID、无公证 → 外发 DMG 需用户手动绕过 Gatekeeper。私有工具可接受，对外分发需补 Developer ID + 公证。
- **死代码**：客户端 `fetchModules()` 调用 `/api/v1/modules`——服务端根本没有该路由（404），当前无调用方；`fetchChanges/fetchSyncStatus` 未被使用（同步为全量快照拉取）。建议删除或实现。
- **遗留产物**：`native/WorkPlannerWidget`（旧"小马排期"产品的桌面小组件，`workplanner://` scheme + 示例数据兜底）与主应用无关，建议移除或移入 archive；`安装包/` 内含历史三端安装包（已 gitignore，纯磁盘卫生）。
- **测试缺口**：`native-mac/Tests` 仅 `CycleCalculatorBoundaryValidation`（49 行）。同步契约（版本冲突/墓碑/每日重点队列）、迁移、备份恢复均无测试覆盖；server 只有手工 verify 脚本。至少应补：securityGuard 验签用例（含重放/过期/伪造 deviceId）、sync push 版本冲突矩阵、迁移幂等。
- **小问题**：`TaskSortMode.startDate` 的 rawValue 为 `"createdAt"`（复制粘贴痕迹）；`SettingsView.body` 连续两次 `.seqraPlainScroll()`；`NSLog` 55+ 处（macOS 无 iOS 隐私弹窗问题，但建议统一为 os_log 便于过滤）；`ServerTaskDTO` 大量 snake/camel 双字段冗余（可用 CodingKeys 归一）。
- **空间/分支无乐观锁**：`ServerSpaceDTO.from` 恒置 `version: nil` → 服务端对空间/模块是后写覆盖（任务有版本锁）。多端并发改空间名/模块顺序会静默丢失。属设计取舍，建议文档化并跟踪。

---

## 6. 值得肯定的设计（勿在重构中丢失）

- **SQL 全参数化 + 事务回滚 + 完整性触发器**（单级 Step、模块-空间一致性、父任务回收站级联），仓库层注释清晰说明每个决策。
- **备份/恢复服务**：`sqlite3_backup` API 在线快照、只读不可变校验（integrity_check + 必备表 + 行数）、恢复前保护备份、move-then-copy + 失败回滚、保留数剪枝——是整库最扎实的部分。
- **同步状态机**：本地 pending 编辑绝不被拉取静默覆盖（`mergeRemoteTasks` 跳过未 synced 记录）、推送确认后才采纳服务端版本、冲突显式标记、Step 起止时间本地保护、每日重点 FIFO 变更队列 + placement ID 重映射、`WorkspaceSyncGate` actor 防并发同步。
- **启动期自我修复**：倒挂日期修正、孤儿 Step 隔离进回收站、缺列/缺表轻量迁移、legacy JSON 迁移带备份。
- **Debug/Release 数据隔离**（`Seqra-Debug` 目录、独立 UserDefaults、demo 数据仅 DEBUG）、legacy 目录迁移一次性复制不污染。
- 服务端：公网来源阻断、协议版本闸门（426 升级提示）、迁移前 `VACUUM INTO` 一致性快照、错误统一 envelope。

---

## 7. 修复优先级建议

1. **立即（P0）**：§3.1 同步 401——推荐"桌面走 127.0.0.1 + QR 用 LAN IP"最小修复，并补验签回归测试。
2. **本迭代（P1）**：§3.2 分离 server 数据库目录（或统一迁移所有权）；§3.3 配对码熵 + 限速 + IP 绑定 + nonce 去重；§3.4 chmod 600 最低加固。
3. **下迭代（P2）**：express body limit + 批量上限、sync_events 保留策略、stopServer 归属校验 + 退出清理、移除开发机回退路径、启动/备份移出主线程。
4. **持续（P3）**：版本号收敛、测试补齐（securityGuard/迁移/备份）、清理死代码与遗留 Widget、README/CHANGELOG 更新。

---

## 附录：关键文件索引

| 文件 | 说明 |
|---|---|
| `native-mac/Seqra/Data/ServerConnectionService.swift` | 同步 HTTP 客户端（无签名——P0 核心） |
| `native-mac/Seqra/SettingsView.swift` | 同步 UI、server 启停、LAN IP 探测（resolvedServerURL/kill/回退路径） |
| `native-mac/Seqra/Data/SQLiteDatabase.swift` | App 侧 schema v6 + 迁移 + 触发器 |
| `native-mac/Seqra/Data/SQLitePlannerRepository.swift` | 任务仓库（参数化 SQL/事务） |
| `native-mac/Seqra/Data/SQLiteBackupService.swift` | 备份/校验/恢复 |
| `native-mac/Seqra/PlannerStore.swift` | 内存状态机 + 同步合并 + 修复 |
| `native-mac/Seqra/AppBrand.swift` | 数据目录/文件命名（与 server 冲突点） |
| `native-mac/Seqra/SeqraApp.swift` | 启动流程（主线程迁移+备份） |
| `server/src/middleware/securityGuard.js` | 设备身份 + 验签守卫 |
| `server/src/security.js` | canonical string / ECDSA 验证 / 公私网校验 |
| `server/src/routes/sync.js` | push/changes/status（版本锁、关系校验） |
| `server/src/routes/pairing.js` | 配对码（P1 安全弱点） |
| `server/src/routes/api.js` | 资源 CRUD |
| `server/src/db.js` / `config.js` / `schema.js` | 打开/迁移/建表（共享库冲突点） |
| `scripts/package-native-mac.sh` | 打包（ad-hoc 签名、node 打包、sqlite 拦截） |
| `docs/security-phase-1.md` | 安全设计（"localhost 免签"原文） |
