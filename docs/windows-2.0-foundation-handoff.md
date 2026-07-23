# Seqra Windows 2.0 底层交接（给 Kimi）

更新：2026-07-18

## 已完成目标

Windows 端已具备一条与 macOS 2.0 同构的独立数据通路：

`Space → Branch (space_modules) → Task`，Task 同时具有 `cycle_id`、一层 `parent_task_id` Step 和同步元数据。新通路不持久化、不上传、更不回退为 `module`。

本轮不改现有 React 的视觉结构。旧 Planner shell 与新 2.0 通路并存，是为便于逐屏替换，不是长期双模型方案。

## 新的可用边界

| 层 | 文件 | 用途 |
|---|---|---|
| Rust 2.0 SQLite | `windows-tauri/src-tauri/src/v2_store.rs` | `seqra-v2.sqlite` schema、事务保存、写后读回、领域校验 |
| Tauri command | `windows-tauri/src-tauri/src/lib.rs` | `load_planner_v2_data` / `save_planner_v2_data` |
| TypeScript 合约 | `windows-tauri/src/domain/plannerV2.ts` | `TaskV2`、`SpaceV2`、`SpaceModuleV2`、前端预校验与 Repository |
| LAN 适配 | `windows-tauri/src/services/lanSyncV2.ts` | v3 任务/空间/分支 payload；无 `module` DTO |

服务端同时已补充 `tasks.cycle_id` 的 schema 迁移与同步保存，因此 Windows/iOS v2 都能保持该字段。

## 数据不变量

- 任务开始日期不得晚于截止日期；
- 有分支时，该分支必须存在且归属于任务空间；
- Step 必须指向存在的父任务，最多一层；
- 所有 v2 保存必须由 `save_planner_v2_data` 完成；Rust 层以 SQLite transaction 保存，并在 commit 后读回验证任务数量；
- 新 UI/同步代码不得读写 `module` 或 `modules`。

## Kimi 接手顺序

1. 新页面直接用 `plannerV2Repository.load()` / `.save()`，不要接旧 `plannerRepository`。
2. 将 `App.tsx` 的状态源从 `PlannerData` 逐屏改为 `PlannerV2Data`。
3. 把模块侧栏换成空间列表与分支列表；任务卡、详情、搜索、筛选展示空间/分支。
4. 新建/编辑任务只编辑 `spaceId`、`spaceModuleId`，不提供周期打标 UI；周期由日期派生，`cycleId` 仅保留传输/持久化。
5. Step 只在任务详情中出现；创建或移动 Step 时继承父任务的空间和分支。
6. 当全部页面已迁移后，删除旧 `schema.rs` 的 modules 表、旧 `db.rs` module 路径、`mockPlannerRepository.ts` 以及 React 的 localStorage 业务兜底。

## LAN 同步使用方式

```ts
const remote = await lanSyncV2.pull(config);
await plannerV2Repository.save(remote);

const local = await plannerV2Repository.load();
await lanSyncV2.push(config, local);
```

UI 合并策略：拉取时先比较 `version / updatedAt / syncStatus`。本地非 `synced` 的修改不能被无条件覆盖；需要进入既有冲突处理界面。不要恢复旧版的“全量替换本地”行为。

## 验收标准

- 创建空间、分支和任务后，重新加载 `load_planner_v2_data`，所有 ID 与归属字段一致。
- 保存“分支不属于空间”、反向日期或二层 Step，命令返回错误且 SQLite 无部分写入。
- `cycleId` 推送至 LAN 服务端、重新 pull 后仍存在。
- 网络 payload 中不存在 `module`；检索 `lanSyncV2.ts` 不应出现此字段。
- 前端静态验证通过：`cd windows-tauri && npm run build`。
- 在 Windows 环境执行 `cargo check` 和 `npm run tauri:build`，再进行一次两端 LAN 推拉。

## 已知环境限制

当前开发机没有 Rust `cargo` 命令，无法在此处运行 `cargo check` 或 Windows 打包；TypeScript/Vite production build 已通过。Rust 代码必须在 Windows CI 或 Windows 开发机运行最终编译与 LAN 集成测试。
