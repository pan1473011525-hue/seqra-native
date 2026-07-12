# Android Phase 2.1 Connection State

分支：`feature/android-phase2`
基线：`da0ad8ec`
范围：真实连接状态、`/health` 检测、前后台检测、网络变化触发、Pull/Push 联动和 Settings 状态展示。

## Scope

- 只修改 Android 客户端。
- 不修改 Server、iOS、Windows、Sync 协议、数据库 schema、Task schema、DailyPlacement schema 或四 Tab 信息架构。
- 不新增后台常驻服务、WorkManager 轮询、扫码配对、冲突中心或自动同步。

## Existing Problem

旧链路把连接状态作为 `SeqraViewModel` 内的临时 `ConnectionStatus` 字段维护。保存 Server URL 后，状态没有统一的会话初始值和自动 health 检查；状态还可能在 Pull/Push 之外长期保留，导致“已配置”被误认为“已连接”。原 Settings UI 显示的是配对信息和这套临时状态，没有可靠的最近健康检查来源。

## State Model

`ConnectionState`：

- `UNCONFIGURED`：没有有效 Server URL，文案“未配对”。
- `IDLE`：已有 URL，但本次会话尚未完成真实检查，文案“未检测”。
- `CHECKING`：health 请求进行中，文案“连接中…”。
- `CONNECTED`：最近一次 health、Pull 或 Push 成功，文案“已连接”。
- `DISCONNECTED`：超时、拒绝连接、DNS/IP 错误、无路由或网络 socket 错误，文案“已断开”。
- `ERROR`：HTTP 错误、响应解析失败、服务身份或同步 guard 不匹配，文案“连接异常”。

`SyncState` 独立表示 `IDLE`、`PULLING`、`PUSHING`、`SUCCESS`、`FAILED`，不再与连接状态混用。

## Health Check

- 复用现有 `GET /health`，未修改 Server。
- 成功标准：HTTP 成功、JSON `ok=true`、`service=seqra-lan-server`、`syncGuardVersion=ios-desktop-field-guard-2026-06-30b`。
- 超时：connect/read/write 3 秒，单次 call 总时限 5 秒。
- 请求在 OkHttp 协程 IO 路径执行，可取消；所有健康检查由 `healthMutex` 串行化，避免并发叠加。
- 网络类异常映射为 `DISCONNECTED`；协议/HTTP/解析/身份异常映射为 `ERROR`。

## Lifecycle

- `MainActivity.onStart()` 通知 ViewModel 进入前台并立即启动检查。
- `MainActivity.onStop()` 停止健康检查 loop。
- 前台每 20 秒最多执行一次轻量 health 检查；后台不轮询。
- App 重启或保存新 URL 后，先进入 `IDLE`，再进入 `CHECKING`，不能瞬间显示 `CONNECTED`。
- ViewModel 只有一个 loop；URL 变化会取消旧 loop。

## Network Callback

- 注册 `ConnectivityManager.registerDefaultNetworkCallback`。
- 网络丢失且没有有效网络时，仅将当前已配置 Server 标记为 `DISCONNECTED`。
- 网络恢复只触发 health check，不直接标记 `CONNECTED`。
- 无网络权限/系统回调注册失败时记录日志，不影响本地任务使用。

## Pull / Push Integration

- Pull 成功：`ConnectionState.CONNECTED`、`SyncState.SUCCESS`，更新 `lastConnectedAt`。
- Push 成功：`ConnectionState.CONNECTED`、`SyncState.SUCCESS`，更新 `lastConnectedAt`。
- Pull/Push 网络失败：`DISCONNECTED`、`SyncState.FAILED`。
- Pull/Push HTTP、协议或解析失败：`ERROR`、`SyncState.FAILED`。
- 断线不清空任务、模块或 Today 本地缓存；仅同步操作失败并反馈。

## Settings UI

- “已配对电脑”仍表示已保存 URL，不等同于在线。
- 卡片单独显示“状态：未检测 / 连接中… / 已连接 / 已断开 / 连接异常”。
- 保留“重新检测”操作，不替代 Pull/Push。
- 显示最近检测时间；成功时保留 health 服务信息。
- 自动检测静默更新状态；手动检测失败显示“无法连接到已配对电脑”。

## Race Condition Protection

- 连接状态绑定当前 Server URL。
- 每次 URL 切换递增 generation，并将状态重置为 `IDLE`；旧请求结果必须匹配 URL + generation 才能更新状态。
- 对话框测试未保存的新地址只执行真实 health，不会把当前已保存 Server 标记为 `CONNECTED` 或覆盖其状态。
- 网络回调、自动检查和手动检查通过同一 mutex 串行化，避免旧结果覆盖新结果。

## Tests

新增 `ConnectionStateMachineTest`，共 8 项：

1. 有 URL 不等于 `CONNECTED`。
2. health 成功：`CHECKING` → `CONNECTED`。
3. 网络失败：`CHECKING` → `DISCONNECTED`。
4. HTTP/协议失败：`CHECKING` → `ERROR`。
5. 旧 Server health 结果不能更新新 Server。
6. Pull 成功进入 `CONNECTED`。
7. Pull 网络失败进入 `DISCONNECTED`。
8. App 启动有 URL 时先为 `IDLE`，不能直接 `CONNECTED`。

结果：`./gradlew :app:testDebugUnitTest` PASS，8 tests PASS。

## Device Validation

状态：PARTIAL

- 目标设备：`c60f921f`，屏幕 1600x2560。
- ADB 初次仍受 5037 旧 daemon 影响；使用受控权限重新访问后恢复，设备显示 `device`。
- 最新 `app-debug.apk` 已安装成功并启动。
- 真机 Settings 在线场景：PASS。已保存 Server URL 后，页面显示“已配对电脑”“状态：已连接”“连接检测成功”，并显示最后检测时间。
- 真机手动重新检测：PASS。点击“重新检测”后保持真实 health 成功状态。
- 真机截图证据：`/private/tmp/seqra-phase21-settings-live.png`。
- Server 停止、Server 恢复、局域网断开、错误 IP、切换 Server URL：NOT TESTED；当前设备连接的 Server 位于另一台局域网电脑，本轮未停止或修改该 Server。
- App 重启：PARTIAL。已强制停止并重新启动 App，进入 Settings 后重新显示 health 成功；启动瞬间 `IDLE/CHECKING` 的 UI 时间窗由单元测试覆盖，尚未截取瞬时画面。
- 未修改系统代理、ADB、Server 或 SSH 配置。

## Deferred Items

- QR pairing。
- Conflict resolution。
- DailyPlacement 双向 mutation。
- Background sync / WorkManager。
- Dark mode 和其他视觉精修。
- ADB 恢复后的真机连接状态完整回归。

## Build Verification

- `git diff --check`：PASS。
- `./gradlew :app:assembleDebug`：PASS。
- `./gradlew :app:testDebugUnitTest`：PASS。
- `./gradlew :app:lintDebug`：PASS，0 errors、9 warnings；warning 为既有 deprecated API、依赖更新、Compose Modifier 参数顺序和缺少应用图标提示。
