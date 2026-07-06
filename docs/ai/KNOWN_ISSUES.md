# Known Issues

## 当前问题

- 问题：`ios/Seqra-iOS` 是嵌套独立 Git 仓库，根仓库不跟踪 iOS 源码。
  - 影响：只看根仓库 `git status` 会漏掉 iOS 变更；提交和回滚范围容易误判。
  - 状态：已确认存在，归属策略待决定。
  - 下一步：决定保持独立仓库、改 submodule，或合并进根仓库，并写入 `docs/ai/DECISIONS.md`。

- 问题：iOS 冲突自动预检、差异快照补齐和关于我们优化已安装到真机，但仍需手机界面手动验收。
  - 影响：进入设置页自动显示同步冲突、字段差异对比、单条/批量处理、按钮文案“保留电脑版本 / 保留手机版本”、保留手机版本后自动推送、手机编辑后进入待推送、冲突后任务继续可见、真实应用图标和版本号显示仍需在 iPhone 上确认。
  - 状态：冲突页、关于页、编辑落库修复、`PendingUpdateQueue` 加固、push rejected 后同步冲突入口显示、`PendingConflictQueue` 独立兜底、设置页自动预检冲突、缺电脑端快照自动回填，以及 push 冲突后/打开冲突页再次补齐电脑端快照均已完成构建、安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
  - 下一步：按“先拉取、手机编辑、电脑也编辑、进入手机设置页”的路径复测，确认不点击推送也出现同步冲突，且差异对比有手机/电脑字段；再测“先离线改手机，联网后进入设置/冲突页或推送”的路径，确认待推送不丢、快照可补齐。

- 问题：iOS 杀后台再打开后看板/待办为空，进入设置页后才恢复。
  - 影响：首屏像是数据丢失，实际是内存拉取缓存被系统清掉，设置页预检重新拉取后才恢复展示。
  - 状态：已新增本地展示缓存 `PulledTaskCache`；拉取、设置页预检、恢复/删除/编辑等会写入缓存，启动时先恢复缓存；首次升级缓存为空且已配对时会静默从电脑端拉取一次填充首屏。已完成 iPhone signed build、安装和启动，版本 `1.4.1`。
  - 下一步：在手机上让任务出现一次后杀后台重开，确认看板/待办无需进入设置页即可显示。

- 问题：iOS 删除同步链路仍需补界面层验收。
  - 影响：服务端/SQLite 已确认能收到 iPhone tombstone；但 Mac UI 自动刷新、回收站界面显示、iOS 再拉取后不复活仍需目视确认。
  - 状态：2026-07-01 真机服务端验收通过，测试任务 `3B1B0EC1-4B03-4664-B0C7-7B2EC98E1838` 已写入 `deleted_at=2026-07-01T09:45:11Z`，`sync_events` 最后一条为 iPhone delete。
  - 下一步：补 Mac UI 回收站和 iOS 再拉取界面确认。

- 问题：macOS 登录项设置曾绕开 `SMAppService.status()` 崩溃路径。
  - 影响：设置页打开稳定性已有兜底，但真实 register/unregister 行为仍需确认。
  - 状态：待复测。
  - 下一步：在安装版 app 中测试登录项开关打开、关闭和重启后状态。

## 风险

- 风险：后续 AI 默认读取 archive 长历史。
  - 影响：上下文占用继续膨胀，且可能被旧状态误导。
  - 规避方式：新会话优先读取 `docs/ai/CURRENT_STATE.md`、`docs/ai/NEXT_ACTIONS.md`、`docs/ai/KNOWN_ISSUES.md`、`docs/ai/DECISIONS.md`。

- 风险：误把 planner date 字段当 ISO timestamp。
  - 影响：同步后任务日期可能漂移到当前日期。
  - 规避方式：保持 `start_date` / `due_date` 为 `yyyy-MM-dd`，timestamp 字段才使用 ISO。iOS 任务卡上的 `26-7-12` 只属于展示层短格式。

- 风险：iOS push 覆盖 desktop-only 字段。
  - 影响：桌面卡片颜色和手动排序丢失。
  - 规避方式：iOS 正常 push 不提交 `note_color` / `sort_order`；server 保留已有值。

- 风险：把本机数据库打进交付包。
  - 影响：交付包泄露本机数据或污染新用户数据。
  - 规避方式：打包继续排除 `server/data`，并检查 app resources。

- 风险：只验证根仓库，不验证 iOS 子仓库。
  - 影响：iOS 修改可能未提交、未归档或未被 diff 检查发现。
  - 规避方式：每次涉及 iOS 时同时运行 `git -C ios/Seqra-iOS status --short --branch`。

- 风险：iOS 展示层被拉取缓存误导。
  - 影响：本地 SwiftData 中已有冲突状态的任务，可能被上一次 pull 得到的旧桌面快照覆盖显示，看起来像手机端任务消失。
  - 规避方式：任务列表合并时让本地 SwiftData 覆盖 pulled cache；手机 push 收到 rejected/version_conflict 后清除对应 pulled cache 条目。

- 风险：iOS 编辑入口拿到 pulled cache 对象。
  - 影响：保存时只改了内存对象，没有把 SwiftData 持久任务标记为 `pendingUpdate`，推送会显示没有待推送更新。
  - 规避方式：普通编辑和详情完成动作都先按 id 找 SwiftData 持久任务；找不到时从当前任务复制入库，再标记待推送。最新加固还新增了 `PendingUpdateQueue`，推送 payload 会合并待更新快照，避免完全依赖 SwiftData 查询。

- 风险：push rejected 冲突只存在于待更新队列。
  - 影响：同步消息能显示冲突数量，但设置页 `syncStatus == .conflict` 查询不到任务。
  - 规避方式：处理 push result 前先把 rejected 的待更新快照 materialize 回 SwiftData，再标记为 `conflict`；同步冲突入口同时合并 `PendingConflictQueue`，避免 SwiftData 查询刷新失败导致入口为空。

- 风险：冲突已存在但没有电脑端快照。
  - 影响：同步冲突页无法显示字段差异，只能看到兜底提示。
  - 规避方式：进入设置页、打开冲突页、push 收到冲突后都会尝试拉取电脑端任务并回填 `conflictRemoteSnapshot`；冲突选择文案统一为“保留电脑版本 / 保留手机版本”。离线时保留冲突和待推送队列，联网后再次补齐。

- 风险：iOS 展示缓存只存在于内存。
  - 影响：杀后台后 `pulledVisibleTasks` / `pulledDeletedTasks` 为空，用户会误以为数据丢失。
  - 规避方式：把拉取/预检得到的展示任务同步写入 UserDefaults 快照缓存，并在启动时恢复；缓存为空时已配对设备会静默拉取电脑端任务填充。

- 风险：详情页快速操作被误认为只能完成任务。
  - 影响：用户可能下意识点底部按钮，却没有改到想要的状态或便签。
  - 规避方式：详情页底部统一为“应用调整”，状态由四个状态按钮选择，便签可直接编辑；完整字段仍进入“编辑完整信息”。
