# Seqra Android 2.0 底层交接（给 Kimi）

更新：2026-07-18

## 已完成目标

Android 已建立与 macOS 2.0 同构的独立数据通路：

`Space → Branch (space_modules) → Task`

任务包含 `cycleId`、`parentTaskId`、`stepOrder` 与同步元数据；新通路不持久化、不展示、不上传旧 `module`。

现有 Compose UI 和 1.5 的 `TaskRepository` 保持不动，目的是让 UI 可以按页面逐步迁移。它们不是 2.0 新功能的数据源。

## 已交付的基础设施

| 层 | 文件 | 责任 |
|---|---|---|
| 2.0 领域模型 | `android/app/src/main/java/com/seqra/mobile/data/v2/PlannerV2Models.kt` | Space、Branch、Task、模型不变量 |
| 本地持久化 | `.../PlannerV2SnapshotStore.kt` | 独立 DataStore 快照，单次 `edit` 原子写入 |
| Repository | `.../PlannerV2Repository.kt` | 新页面唯一读写入口 |
| 同步 payload | `.../SeqraV2SyncCodec.kt` | 协议 v3，包含空间、分支、`cycle_id`，不包含 `module` |

服务器已在本轮 iOS/Windows 基座中加入 `tasks.cycle_id`，可承接 Android v3 payload。

## 数据不变量

- `startDate <= dueDate`；
- 指定分支时，分支必须存在、未删除，并归属于任务空间；
- Step 必须有父任务且只允许一层；
- `PlannerV2Repository.replace()` 会先校验，再以 DataStore 的单事务写入；失败时不得在 UI 中报“保存成功”；
- 新代码禁止导入 `SeqraTask`、`SeqraModule` 或使用 `module`。

## Kimi 接手顺序

1. 在 ViewModel 新增 `PlannerV2Repository`，启动时调用 `restore()` 并订阅 `data`。
2. 先迁移任务详情和编辑页：用 `TaskV2.spaceId / spaceModuleId`，删除五模块编辑器。
3. 迁移任务卡、搜索、筛选与通知：解析并显示 `空间 / 分支`，不再展示模块。
4. 迁移空间页，管理 `SpaceV2`、`SpaceModuleV2`；Step 仅在详情页显示。
5. 接入同步时用 `SeqraV2SyncCodec.pushPayload(data, deviceId)`；拉取响应映射为 `PlannerV2Data` 后调用 `replace()`。拉取不可覆盖本地 `syncStatus != SYNCED` 的数据，应走冲突页。
6. 全部页面迁移后删除 1.5 的快照 codec、`ModuleListCodec`、旧 `TaskRepository` 和所有 UI 的 `module` 用法。

## 验收标准

- 新建空间、分支、带归属的任务，重启 app 后 ID、空间、分支、`cycleId`、Step 顺序均不丢失。
- 尝试保存反向日期、跨空间分支或二层 Step 时失败，原快照保持不变。
- v3 push JSON 不出现 `module`；包含 `project_id`、`space_module_id`、`cycle_id`、`parent_task_id`、`step_order`。
- LAN push/pull 后 `cycleId` 不丢失；本地未同步变更不被全量拉取静默清除。
- 执行 `cd android && ./gradlew :app:compileDebugKotlin` 成功；最后在真机做 LAN 联调。

## 本轮已验证

`./gradlew :app:compileDebugKotlin` 已通过。
