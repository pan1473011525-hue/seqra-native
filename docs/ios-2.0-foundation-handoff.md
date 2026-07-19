# Seqra iOS 2.0 底层交接（给 Kimi）

更新：2026-07-18

## 已完成的总目标

**iOS 以 macOS 2.0 为唯一产品数据源，具备 Space → Branch → Task 模型、可传输的 `cycle_id`、显式持久化失败和非破坏性拉取。**

本轮有意不做视觉重构；UI 接手时应直接消费新模型，不能重新引入 `module`。

## 已落地的底层约定

| 领域 | 现状 | UI 使用方式 |
|---|---|---|
| 任务归属 | `TaskItem.spaceID`、`spaceModuleID` | 用空间/分支名称展示、搜索、筛选和编辑 |
| 周期关联 | `TaskItem.cycleID`，同步 JSON 键为 `cycle_id` | 周期仍按日期派生；不要新增周期手工选择 UI |
| Step | `parentTaskID` + `stepOrder`，只允许一层 | 只在详情页显示 Step；不要在主列表平铺 |
| 同步 | `syncProtocolVersion = 3`、`modelRevision = 3` | 仅通过 `SyncService` 推拉；不要另建网络路径 |
| 写入 | `TaskDataStore.saveAndVerify` | 新增数据层写入必须显式处理 `TaskDomainError`，禁止 `try? save()` |
| 拉取 | `replaceLocalTasksFromDesktop` 已改为合并 | 名称是旧名；行为不再先清空本地数据 |

## 重要文件

- `ios/Seqra-iOS/Seqra-iOS/Models/TaskModels.swift`：2.0 任务持久化字段。
- `ios/Seqra-iOS/Seqra-iOS/Models/TaskDataStore.swift`：领域校验、写后读回校验。
- `ios/Seqra-iOS/Seqra-iOS/Network/SyncService.swift`：v3 DTO、推拉、冲突合并。
- `ios/Seqra-iOS/Seqra-iOS/Network/PendingDeleteQueue.swift`：离线删除快照已携带 `cycleID`。
- `ios/Seqra-iOS/Seqra-iOS/StorageMigrationSafety.swift`：模型快照版本升为 v4。
- `server/src/schema.js`、`server/src/routes/sync.js`：LAN 服务端已经增加 `tasks.cycle_id` 的创建、迁移与同步保存。

## Kimi 首要接手清单

1. 全工程替换 `task.module`：
   - 卡片/详情/通知：显示空间名与分支名；无归属时显示“未归属空间”。
   - 搜索：检索任务标题、空间名、分支名，不检索模块。
   - 编辑器：删除硬编码五模块；只保留空间和分支选择。
   - 冲突 diff：删除“模块”行，增加或保留空间/分支行。
2. 删除 `TaskItem.module`、`TaskConflictSnapshot.module`、`PendingDeleteTombstone.module` 与 `PendingUpdateSnapshot.module` 的**临时展示 shim**。它们已经不持久化，当前恒返回空字符串，只为保证 UI 分阶段改造期间可编译。
3. 删除 `SharedModuleStore.swift` 与服务端 `/api/v1/modules` 的产品入口；不得将其接回新 UI。
4. 将所有页面的“项目/项目分支/模块”术语统一为“空间/分支”。
5. UI 改完后，扫描确认 `rg -n '\.module|module:' ios/Seqra-iOS/Seqra-iOS --glob '*.swift'` 只可能命中 `spaceModule` 这类技术命名，不能存在任务扁平 `module`。

## 数据层不变量

`TaskDomainValidator` 的错误必须展示或记录，不得吞掉：

- `startDate <= dueDate`；
- 同一个同步批次中任务 ID 不重复；
- Step 最多一层；
- 分支必须存在、未删除，并且属于任务的空间。

服务端已有同类 Space/Branch/Step 校验。iOS 拉取在落库前校验任务形状；空间与分支会先合并，再合并任务。

## 验收标准

### 数据与同步

- 新建一条带空间、分支和 `cycleID` 的任务，推送后服务端 `tasks.cycle_id` 与 iOS 一致；重新拉取后 `cycleID` 不丢失。
- 手动拉取远端任务时，本地未同步编辑不会因“先删后插”消失；应保留并进入现有冲突语义。
- 服务端返回重复 ID、反向日期或二层 Step 时，iOS 不写入不合法数据，并向调用方返回错误。
- SwiftData 保存失败时不再静默成功；调用方得到 `TaskDomainError.persistence`。

### UI 接手完成后

- 新建、编辑、卡片、详情、通知、搜索、汇报、冲突页均不读取任务 `module`。
- 无空间/分支的任务可正常显示和同步。
- 有分支的任务显示 `空间 / 分支`，Step 继承父任务归属。

### 构建

```bash
xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj \
  -scheme Seqra-iOS -sdk iphonesimulator -configuration Debug \
  -derivedDataPath /private/tmp/seqra-ios-dd build CODE_SIGNING_ALLOWED=NO
node --check server/src/schema.js
node --check server/src/routes/sync.js
```

当前工作环境没有可用的 iOS Simulator runtime；若 `xcodebuild` 最终只报 Asset Catalog 的 runtime 不可用，属于环境限制，不是 Swift 编译错误。请在有 Simulator runtime 的 Mac 上执行最终 build 与真机推拉验证。

## 明确不在本轮范围

- 今日页 Hero 卡、周期甘特、数据页、回收站 UI；
- Tab 重排、颜色 token 和术语的视觉精修；
- 将今日重点 JSON 队列收编为 SwiftData。该项应在 UI 稳定后单独迁移，避免同时改变任务与今日重点两套持久化边界。
