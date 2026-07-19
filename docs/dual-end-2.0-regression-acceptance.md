# Seqra 2.0 macOS ↔ iOS 双端互联回归验收

更新时间：2026-07-19
范围：仅数据、同步、服务端与验收；macOS/iOS UI 冻结继续生效。

## 主端与契约

- macOS 主端源码唯一位置：`native-mac/`；`windows-tauri/` 是独立 Windows 客户端，不能作为 macOS 排障或数据主权依据。
- macOS、iOS 推送均使用 `syncProtocolVersion = 3`；任务载荷必须双向携带 `project_id`、`space_module_id`、`cycle_id`、`parent_task_id`、`step_order`。
- 服务端 schema 为 v5。`GET /api/v1/tasks?includeDeleted=1` 是移动端全量拉取入口；它只能读取，不得在响应中做 WAL checkpoint 或其他写式维护。
- macOS 与 Node 服务必须打开同一文件：`~/Library/Application Support/Seqra/seqra.sqlite`。恢复/换库后必须重启旧 Node 进程，避免 inode 分裂。

## 自动验收（本次已通过）

1. `node --check server/src/db.js && node --check server/src/routes/{api,sync}.js`。
2. `npm --prefix server run verify:v2-migration`：旧库升级到 schema v5，含 `tasks.cycle_id` 与可恢复快照。
3. `npm --prefix server run verify:v2-sync`：protocol v3 推送 Space → Branch → Task → Step，随后走 iOS 使用的 tasks 拉取接口，确认 `cycle_id` 未丢失；并模拟“mac 先修改、iOS 带旧服务端版本推送”，断言服务端返回 `version_conflict` 且 mac 改动不被覆盖。
4. `./scripts/build-native-mac.sh`：真实 macOS 原生端编译通过。

## 设备回归门槛（必须全部通过才可宣告“双端互联通过”）

在同一 Wi-Fi 下，以 macOS 原生端启动 LAN 服务后，使用 iOS 扫码配对并依序验证：

1. mac 新建空间、分支、带 `cycleID` 的任务和一个 Step；iOS 拉取后数量、ID、归属和 cycle 均一致。
2. iOS 修改任务标题/状态/日期并推送；mac 刷新后字段与版本一致。
3. mac 移动任务至另一分支并推送；iOS 拉取后不出现旧分支残影或重复任务。
4. 任一端删除任务并同步；另一端收到墓碑，回收站语义保持一致。
5. 两端离线修改同一任务后分别推送；发生显式版本冲突，未同步本地修改不被静默覆盖。
6. 配对后的首次拉取和连续拉取均无 HTTP 500。若失败，记录 Node PID、`lsof -p <pid>` 的 sqlite inode 与 mac 进程打开的 inode；两者不一致时停止旧 Node 后重试。

## 同任务并发修改：冲突回归（2026-07-19）

- 根因：iOS 对既有任务的本地编辑曾将 `version` 预先加一。若 mac 与 iOS 都从版本 N 修改，mac 直接写入共享库成为 N+1，iOS 又携带本地伪造的 N+1 推送，服务端会将其误判为同版本更新并覆盖 mac 改动。
- 修复：iOS 的既有任务编辑、移动、状态变化、删除与恢复只更新内容、同步状态和修改时间，保留最后一次从服务端获得的 `version` 作为乐观锁令牌；仅服务端接受推送后递增版本并回传。服务端对所有既有任务变更（包括墓碑与恢复）统一校验该版本，版本缺失或不一致都会被拒绝为 `version_conflict`，现有冲突快照和“保留本地 / 保留远端”UI 随即生效。
- 自动验证：上述并发编辑，以及“mac 先修改、iOS 以旧版本删除 / 恢复”的场景已纳入 `verify:v2-sync`；iOS Simulator Debug 编译通过。iOS 源码按仓库规则被忽略，实际真机安装包必须来自当前工作区。
- 真机验收步骤：先让 iOS 与 mac 都拉到同一任务的版本 N；两端离线分别编辑该任务；先在 mac 写入/同步，再在 iOS 点击推送。合格结果是 mac 修改保持不变，iOS 出现同步冲突并可选择“保留本地”或“保留远端”。任一端静默覆盖另一端即不合格。
- 独立变更收敛：若 mac 修改父任务字段、iOS 新建该父任务的 Step，它们不是同一记录的竞争，应同时保留。iOS 推送成功后必须自动回拉权威任务快照，手机与 mac 均展示“更新后的父任务 + 新 Step”；不得只在 mac 端显示合并结果。该场景已于 2026-07-19 在真机完成回归，通过。

## 判定

- 自动验收全部通过仅说明合同与 mac 编译闭环，不替代设备联调。
- 核心双端互联已验收：2026-07-19，owner 在已配对 iPhone 真机确认手机端拉取、推送均正常。
- 移动、删除仍属于扩展回归项。同步冲突已修复并通过自动回归，待本次更新安装到真机后按上节完成一次人工验收；在此之前不可将冲突交互标为真机已验收。

## 本机部署诊断（2026-07-19）

- iOS Debug 已在已配对的 iPhone 17 Pro Max 安装并启动。
- 已安装 macOS App 先前启动的 Node 服务报告 schema v4；重启后确认 schema v5，并与 macOS App 打开同一 `seqra.sqlite` inode。
- 真实 500 根因是 macOS 2.0 SQLite 已不含扁平 `tasks.module`，但服务端 `/api/v1/tasks` 仍在 SELECT 该列。v3 数据路径现已移除该依赖；重启服务后真实 `GET /api/v1/tasks?includeDeleted=1` 返回 200（34 条任务）。
- 运行中服务的只读载荷审计通过：34 条任务、3 个空间、15 个分支；不存在遗留 `module` 键，且每个任务的空间/分支引用均有效。
- macOS 设置页已成功生成一次有效的 iOS 扫码配对码，证明配对服务可达。
- 仍需按上面的六项完成 iPhone 的扫码、拉取、编辑推送、移动、删除与冲突操作，才可把发布状态改为“已验收”。
