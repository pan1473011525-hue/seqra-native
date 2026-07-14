# Android Phase 1 开发计划

> 生成日期：2026-07-11  
> 基于：`android-architecture-audit.md`、`android-feature-alignment-plan.md`、`cross-platform-development-pitfalls.md`  
> 分支：`feature/android-phase1` ← `main` (8d856e2a)

---

## 1. 当前 Android 状态

### 1.1 Git 状态

| 项目 | 值 |
|------|-----|
| 当前分支 | `main` |
| 基础 commit | `8d856e2a` |
| Phase 1 分支 | `feature/android-phase1` (已存在，未检出) |
| Tracked files | Clean |
| 开发起点 | `git checkout feature/android-phase1`（基于最新 main） |

### 1.2 技术栈

| 维度 | 值 |
|------|-----|
| Kotlin | 2.0.21 |
| Compose BOM | 2024.12.01 (Material 3) |
| AGP | 8.7.3 |
| Gradle | 8.9 |
| minSdk / targetSdk | 26 / 35 |
| HTTP | OkHttp 4.12.0 |
| 本地存储 | DataStore Preferences (JSON 快照) |
| 架构 | MVVM + Repository + StateFlow |
| 导航 | 手动 tab 切换（无 Navigation Compose） |
| DI | 无（ViewModel 内直接 new） |

### 1.3 当前功能对照

| 功能域 | 状态 |
|--------|------|
| 看板 (Board) | Shell 存在，chip 纯装饰不过滤，搜索/排序按钮死链接 |
| 待办 (Todo) | 基础分组存在，缺少逾期、滑动操作 |
| 任务详情 | 只读展示完整，仅状态+便签可快速编辑 |
| 完整编辑 | ❌ 缺失（只有 `addDraftTask()` 创建固定文案草稿） |
| 删除/回收站 | ❌ 缺失（模型字段 `deletedAt` 存在，UI 无） |
| 同步 (pull/push) | ✅ 基础回路可用 |
| 配对 | ✅ 手动 IP+端口输入，health check |
| Daily Board | ❌ Phase 2 |
| 通知 | ❌ Phase 2 |

### 1.4 关键架构缺口

1. **无 Navigation Compose**：子页面（回收站、冲突、编辑器）无法实现
2. **DataStore JSON 快照**：无查询能力，缓存未绑定 `serverURL` namespace（§16 风险）
3. **单 ViewModel 膨胀**：`SyncUiState` 14 字段，随功能增长会恶化
4. **`feedbackMessage` 重复消费**：tab 切换时 snackbar 可能重复触发
5. **Pull 不解析 `modules`**：数据丢失
6. **Push accepted 无 task 时不更新 version**：版本乐观锁缺陷

---

## 2. Phase 1 开发顺序

```
Step 1: Navigation Compose     ← 基础架构（阻塞后续所有子页面）
Step 2: 数据层完善              ← 缓存安全 + modules 解析
Step 3: Task 列表               ← 看板过滤/排序/搜索 + 待办逾期
Step 4: Task 编辑               ← 完整编辑器（新建 + 编辑）
Step 5: 删除/回收站             ← 软删除 + 垃圾箱列表 + 恢复
Step 6: 同步接入                ← version 回写 + 一次性事件 + 冲突最小展示
```

---

## 3. 逐步开发详情

### Step 1: Navigation Compose

**目标**：引入 `androidx.navigation:navigation-compose`，建立标准导航图，替换当前手动 tab + 条件渲染。

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `app/build.gradle.kts` | 新增依赖 `androidx.navigation:navigation-compose` |
| `MainActivity.kt` | 重构：`setContent` → `NavHost`，移除手动 `selectedTab` / `selectedTaskId` / `BackHandler` × 2 |
| `navigation/SeqraTab.kt` | 保留 enum，增加 route 常量 |
| `ui/board/BoardScreen.kt` | 移除内联 `NewTaskDialog`（后续迁入编辑器），卡片的 `onOpenTask` 改为 `navController.navigate("task/{id}")` |
| `ui/todo/TodoScreen.kt` | `onOpenTask` 改为导航 |
| `ui/detail/TaskDetailScreen.kt` | 从条件渲染改为独立 composable destination |
| `ui/settings/SettingsScreen.kt` | 死链接行 → `navController.navigate(...)` |

**导航图设计**：

```
NavHost(startDestination = "main") {
    composable("main")           → MainScreen (Board / Todo / Settings tabs)
    composable("task/{taskId}")  → TaskDetailScreen
    composable("task/new")       → TaskEditorScreen (新建)         // Step 4 实现
    composable("task/{taskId}/edit") → TaskEditorScreen (编辑)     // Step 4 实现
    composable("recycle-bin")    → RecycleBinScreen                // Step 5 实现
    composable("conflicts")      → ConflictListScreen (只读占位)   // Step 6 实现
}
```

**风险**：

| 风险 | 等级 | 缓解 |
|------|------|------|
| Navigation Compose 学习曲线 | 🟡 中 | 仅引入基础 `NavHost` + `composable`，不用 nested nav graphs |
| `rememberSaveable` 迁移 | 🟡 中 | tab 选中状态使用 `saveState` / `restoreState` 或保持在 ViewModel |
| 与现有 `BackHandler` 冲突 | 🟢 低 | 全部移除旧 BackHandler，Navigation 自动管理返回栈 |
| `SeqraViewModel` 跨 screen 共享 | 🟢 低 | 继续保持单 ViewModel，各 screen 通过参数取数据 |

**验证方式**：

1. 构建成功，无编译错误
2. 三个 tab 正常切换，底部导航高亮正确
3. 点击任务卡片 → 进入详情页，按返回 → 回到列表
4. 旋转屏幕 → tab 状态保持
5. 设置页无死链接（即使目标页面是占位）

---

### Step 2: 数据层完善

**目标**：修复缓存 namespace 隔离 + 数据完整性，确保后续功能数据基础可靠。

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `data/local/SettingsDataStore.kt` | `cachedTasks` 按 `serverURL` 分 namespace 存储 |
| `data/repository/TaskRepository.kt` | `restoreCachedTasks()` 使用当前 serverURL 对应的缓存；新增 `getModules()` 解析逻辑 |
| `data/remote/SeqraApiClient.kt` | `fetchTasks()` 同时解析 `modules` 数组（当前只取 `data.tasks`） |
| `data/model/TaskModels.kt` | 新增 `SeqraModule` data class（如需要）或先用 `List<String>` |
| `viewmodel/SeqraViewModel.kt` | `SyncUiState` 新增 `modules: List<String>` 字段 |

**关键规则（来自 §16）**：

> 移动端 pulled cache 必须绑定 `serverURL`。切换配对目标时，不得复用旧 Server 缓存。本地 `deletedAt` 和 pending delete tombstone 必须优先于 pulled cache。

**实现方案**：

```
DataStore Key 设计：
  "cache_{serverURL_hash}_tasks"  → List<SeqraTask> JSON
  "cache_{serverURL_hash}_modules" → List<String> JSON

restoreCachedTasks():
  if serverURL 为空 → 使用 MockTasks (开发阶段)
  else → 读取 "cache_{serverURL_hash}_tasks"
  
切换 serverURL 时：
  旧缓存不删除（保留用于切回），但绝不参与当前列表合并
```

**风险**：

| 风险 | 等级 | 缓解 |
|------|------|------|
| DataStore key 动态命名不标准 | 🟢 低 | DataStore Preferences 支持任意 string key |
| 旧缓存数据格式兼容 | 🟡 中 | `restoreCachedTasks` 先尝试读旧 key `task_snapshot_json`，迁移后删除 |
| `modules` 解析影响 pull 性能 | 🟢 低 | modules 数组很小（通常 < 20），随 tasks 一并返回 |

**验证方式**：

1. 配对一个 Mac → 拉取任务 → 任务列表正确
2. 切换到另一个 Mac（或修改 serverURL）→ 拉取 → 旧 Mac 的任务不出现
3. 切回第一个 Mac → 拉取 → 任务恢复（如果是同一批）
4. Pull 后 modules 列表非空 → 编辑器模块选择器有选项（Step 4 使用）
5. 已有本地修改（PENDING_UPDATE）→ 切换 serverURL 后本地修改保留

---

### Step 3: Task 列表

**目标**：实现看板过滤/排序/搜索 + 待办逾期分组，将已有 UI shell 变为真实功能。

#### 3a. 看板 (BoardScreen)

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `ui/board/BoardScreen.kt` | BoardRange chip → 实际过滤任务；搜索框功能实现；排序按钮功能实现 |
| `viewmodel/SeqraViewModel.kt` | 新增 `boardRange`、`searchQuery`、`sortBy` 状态；新增 `filteredBoardTasks` 派生计算 |
| `data/model/TaskModels.kt` | 可能需要 `BoardSortBy` enum |

**功能清单**：

- BoardRange (周/月/季度/全览) 根据 `dueDate` 过滤
- 日期副标题动态计算（如 "7/7 - 7/13"）
- 搜索：标题、模块、负责人、便签 模糊匹配
- 排序：截止日期 / 优先级 / 状态
- 完成状态过滤：未完成（默认） / 已完成
- 空态提示："这个周期暂无任务"

#### 3b. 待办 (TodoScreen)

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `ui/todo/TodoScreen.kt` | 新增"已逾期"分组 + 红色警示样式；状态过滤对齐 iOS（全部/规划中/推进中） |
| `viewmodel/SeqraViewModel.kt` | 新增 `todoFilter` 状态 |

**功能清单**：

- 分组：已逾期 / 今天截止 / 明天截止 / 本周稍后 / 以后
- 逾期任务红色 `dueDate` 文字 + 左侧红色 accent bar
- 状态过滤：全部 / 规划中 / 推进中（移除"已完成"）
- 空态提示

**风险**：

| 风险 | 等级 | 缓解 |
|------|------|------|
| 日期计算时区偏移 | 🔴 高 | 使用 `LocalDate.parse(dueDate)` → `isBefore(LocalDate.now())`，不做 UTC 转换 |
| 搜索性能 | 🟡 中 | 当前 DataStore 全量加载，任务量 < 500 时 `filter { }` 性能足够 |
| 排序按钮交互 | 🟢 低 | 简单 chip/dropdown 切换，不涉及动画 |
| `SyncUiState` 膨胀 | 🟡 中 | 搜索/排序/过滤状态加到 localState，不持久化；Phase 2 拆分 |

**验证方式**：

1. 看板 → 切换"本周" → 仅显示本周截止的任务
2. 看板 → 输入搜索词 → 实时过滤
3. 看板 → 按优先级排序 → 高→中→低
4. 看板 → 显示已完成 → 仅显示 DONE 状态
5. 看板 → 空态显示提示文案
6. 待办 → 已逾期分组显示红色
7. 待办 → 今天截止 / 明天截止正确分组
8. 待办 → 状态过滤 chip 切换正确

---

### Step 4: Task 编辑

**目标**：实现完整任务编辑器（新建 + 编辑），替代 `addDraftTask()` 固定草稿。

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `ui/editor/TaskEditorScreen.kt` | **新增**：完整编辑表单 |
| `ui/detail/TaskDetailScreen.kt` | "编辑完整信息"按钮 → `navController.navigate("task/{id}/edit")` |
| `ui/board/BoardScreen.kt` | "+" 按钮 → `navController.navigate("task/new")` |
| `viewmodel/SeqraViewModel.kt` | 新增 `createTask(task)` / `updateTask(task)` 方法 |
| `data/repository/TaskRepository.kt` | 新增 `insertLocal(task)` / `updateLocal(task)`；删除 `createAndroidDraft()` / `addAndroidDraft()` |
| `navigation/SeqraTab.kt` | 新增 route 常量 |

**编辑器字段**：

| 字段 | 控件 | 备注 |
|------|------|------|
| 标题 | `OutlinedTextField` | 必填 |
| 模块 | `ExposedDropdownMenu` | 选项来自 pull 解析的 modules + "手机端" |
| 负责人 | `OutlinedTextField` | 默认"我" |
| 开始日期 | `DatePickerDialog` | `yyyy-MM-dd` 本地日期 |
| 截止日期 | `DatePickerDialog` | `yyyy-MM-dd` 本地日期 |
| 优先级 | `FilterChip` 组 | 低/中/高 |
| 状态 | `FilterChip` 组 | 待开始/规划中/推进中/已完成 |
| 便签颜色 | 6 色 grid | paper (默认) / red / orange / yellow / green / blue / purple |
| 便签 | `OutlinedTextField` | 多行 |

**同步标记**：

- 新建 → `syncStatus = PENDING_CREATE`
- 编辑已有 → `syncStatus = PENDING_UPDATE`（如原本 SYNCED）
- `updatedAt` = `Instant.now()`
- `lastModifiedBy` = `"android"`

**风险**：

| 风险 | 等级 | 缓解 |
|------|------|------|
| DatePicker 返回 UTC → 日期偏移 | 🔴 高 | 使用 `LocalDate` + `DateTimeFormatter.ISO_LOCAL_DATE`，不用 `toISOString().slice(0,10)` |
| 编辑器中途退出数据丢失 | 🟡 中 | 暂不回存草稿（Phase 2）；退出前弹出确认对话框 |
| modules 列表为空时模块选择器 | 🟢 低 | fallback 选项：["手机端", "同步", "移动端", "视觉", "数据"] |
| 状态切换联动进度 | 🟡 中 | `TaskStatus.defaultProgress` 自动计算，编辑器不暴露进度编辑 |
| 快速编辑 vs 完整编辑冲突 | 🟡 中 | 详情页快速编辑保留（状态+便签），完整编辑器覆盖所有字段 |

**验证方式**：

1. 看板 "+" → 打开空白编辑器 → 填写标题+模块 → 保存 → 列表出现新任务（PENDING_CREATE）
2. 详情页 "编辑完整信息" → 打开预填编辑器 → 修改标题/日期 → 保存 → 返回详情页显示更新
3. 编辑器 → DatePicker → 选择日期 → 保存后 `dueDate` 为 `yyyy-MM-dd` 格式，不偏移
4. 编辑器 → 所有字段填写 → 保存 → 所有字段值正确
5. 编辑器退出 → 确认对话框出现
6. 杀死进程重启 → 新建任务保留（PENDING_CREATE 在 DataStore 缓存中）

---

### Step 5: 删除 / 回收站

**目标**：实现软删除 + 回收站列表 + 恢复 + 永久删除。

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `ui/recyclebin/RecycleBinScreen.kt` | **新增**：回收站页面 |
| `ui/detail/TaskDetailScreen.kt` | 新增"删除任务"按钮 |
| `ui/board/BoardScreen.kt` | 卡片长按/滑动 → 删除（可选，先做详情页删除） |
| `ui/todo/TodoScreen.kt` | 同上 |
| `ui/settings/SettingsScreen.kt` | "回收站"行 → `navController.navigate("recycle-bin")` |
| `viewmodel/SeqraViewModel.kt` | 新增 `softDeleteTask(id)` / `restoreTask(id)` / `permanentlyDeleteTask(id)` |
| `data/repository/TaskRepository.kt` | 新增 `markDeleted(id)` / `restoreDeleted(id)` / `permanentlyDelete(id)` |

**操作定义**：

| 操作 | `deletedAt` | `syncStatus` | 列表可见性 |
|------|-------------|-------------|-----------|
| 软删除 | `Instant.now()` | `PENDING_DELETE` | 隐藏在 activeTasks |
| 恢复 | `null` | `PENDING_UPDATE` | 重新出现在 activeTasks |
| 永久删除 | —（从列表移除） | — | 从回收站消失 |

**回收站 UI**：

- LazyColumn 展示 `deletedTasks`
- 每项：标题 + 模块 + 删除时间
- 左滑 → 恢复（红色/绿色）
- 右滑 → 永久删除（红色）
- 空态："回收站为空"
- 顶部栏显示 `deletedTasks.size` 计数

**风险**：

| 风险 | 等级 | 缓解 |
|------|------|------|
| 删除后 push tombstone | 🟡 中 | `toPushJson()` 已有 deletedAt tombstone 格式 → Server 正确处理 |
| 恢复后旧 pulled cache 复活 | 🔴 高 | §16：本地 pending delete 优先于 pulled cache；恢复时 `lastModifiedBy = "android"` |
| 滑动删除手势冲突 | 🟢 低 | Phase 1 仅在详情页做删除按钮，滑动延后 |
| 回收站空态 | 🟢 低 | 标准 empty state |

**验证方式**：

1. 详情页 → 删除任务 → 返回看板 → 任务消失
2. 设置页 → 回收站 → 显示被删任务（含删除时间）
3. 回收站 → 恢复 → 任务重新出现在看板（PENDING_UPDATE）
4. 回收站 → 永久删除 → 任务从回收站消失
5. 杀死进程重启 → 被删任务仍在回收站（不在看板）
6. Push 删除任务 → Server 收到 tombstone → 确认 Mac 端任务消失
7. 拉取后 → 被删任务不在看板中（不被 pulled cache 复活）

---

### Step 6: 同步接入

**目标**：修复版本乐观锁 + 一次性事件 + 最小冲突展示。

**涉及文件**：

| 文件 | 变更 |
|------|------|
| `data/repository/TaskRepository.kt` | `applyPushResult()` 修复：accepted 无 task 对象时也更新 version/syncStatus |
| `viewmodel/SeqraViewModel.kt` | `feedbackMessage` 改为 `Channel<UiEvent>` + `receiveAsFlow()` |
| `MainActivity.kt` | snackbar 改用 `LaunchedEffect` 收集 `UiEvent`，避免重复消费 |
| `ui/conflicts/ConflictListScreen.kt` | **新增**：只读冲突列表 |
| `ui/settings/SettingsScreen.kt` | "同步冲突"行 → 可点击，进入 ConflictListScreen |

**6a. Push version 回写修复**

```kotlin
// 当前问题：accepted 无 task 对象时，version/syncStatus 不更新
// 修复：accepted 中即使无 task 对象，也要更新 syncStatus + lastSyncedAt

acceptedById.containsKey(task.id) -> ...  // 有 task 对象，全量替换
result.accepted.any { it.id == task.id } -> task.copy(
    syncStatus = TaskSyncStatus.SYNCED,
    lastSyncedAt = now,
    version = ... // 取 accepted 中的 serverVersion
)
```

**6b. 一次性事件**

```kotlin
// 当前问题：feedbackMessage 在 StateFlow 中，tab 切换时重复触发
// 修复：使用 Channel

sealed class UiEvent {
    data class ShowSnackbar(val message: String) : UiEvent()
}

private val _events = Channel<UiEvent>(Channel.BUFFERED)
val events = _events.receiveAsFlow()

// ViewModel 发送事件
_events.send(UiEvent.ShowSnackbar("操作成功"))

// UI 收集事件（LaunchedEffect 单次消费）
LaunchedEffect(Unit) {
    viewModel.events.collect { event ->
        snackbarHostState.showSnackbar(event.message)
    }
}
```

**6c. 冲突最小展示**

- ConflictListScreen：LazyColumn 显示 `conflictTasks`
- 每项：标题 + 模块 + 冲突原因（从 lastError 取）
- 空态："无同步冲突"
- **不实现冲突解决**（Phase 2），仅可查看

**风险**：

| 风险 | 等级 | 缓解 |
|------|------|------|
| Channel 机制引入复杂度 | 🟡 中 | 仅替换 `feedbackMessage`，其他 StateFlow 不变 |
| version 回写逻辑改动 | 🟡 中 | 只改 `applyPushResult` 局部逻辑，加单元测试注释 |
| 冲突列表只读 → 用户困惑 | 🟢 低 | 显示"冲突解决将在后续版本支持" |

**验证方式**：

1. 编辑任务 → push → 任务 `syncStatus` = SYNCED，`version` 更新
2. 同一任务在 Mac 和 Android 同时编辑 → push 后被拒绝 → `syncStatus` = CONFLICT
3. Snackbar 只在操作完成后显示一次，tab 切换不重复
4. 冲突列表显示 CONFLICT 状态的任务，不可操作（只读）

---

## 4. 暂缓功能（Phase 2+）

| 功能 | 暂缓原因 | 计划阶段 |
|------|----------|----------|
| Daily Board (今日任务) | 需 `daily_task_placements` 全套模型 | Phase 2 |
| Task Summary (任务总结) | 依赖 Daily Board | Phase 2 |
| Room 数据库迁移 | 当前 DataStore 够用（< 500 条） | Phase 2 |
| Hilt DI 容器 | 当前无 DI 不阻塞功能 | Phase 2 |
| ViewModel 拆分 | 单 VM 够用，拆分为时尚早 | Phase 2 |
| Retrofit/Ktor 重写网络层 | OkHttp 手写在当前规模够用 | Phase 2 |
| Moshi/kotlinx.serialization | org.json 够用 | Phase 2 |
| 通知系统 | 依赖 WorkManager + 产品设计 | Phase 2 |
| 二维码扫描配对 | 手动输入 IP 够用 | Phase 3 |
| Canvas | 产品边界明确，移动端不实现 | 不做 |
| 多设备协调 | 当前单 Server 够用 | Phase 3 |
| 深色模式手动切换 | 跟随系统够用 | Phase 2 |
| 卡片滑动操作 | 详情页按钮够用 | Phase 2 |

---

## 5. 开发约束（不可违反）

| # | 约束 | 来源 |
|---|------|------|
| C.1 | `SeqraTask` 字段与 Mac/iOS/Server 对齐，不可增减 | audit §6.1 |
| C.2 | 日期使用 `yyyy-MM-dd` 本地格式，不做 UTC 切片 | pitfalls §14 |
| C.3 | Canvas 不进入同步，Android 不实现 Canvas | pitfalls §7, §11 |
| C.4 | 不修改 Server API / 数据库 / 同步协议 | alignment §3.3 |
| C.5 | 不新增 Android-only Task 字段 / syncStatus 值 | alignment §6 |
| C.6 | pulled cache 绑定 `serverURL` namespace | pitfalls §16 |
| C.7 | Push 带 `version`，accepted 后回写新 version | audit §C.7 |
| C.8 | 同步状态生命周期不可跳过中间状态 | audit §C.8 |
| F.8 | Phase 1 不引入 Room/Hilt/Retrofit 等重量级依赖 | audit §5.4 |

---

## 6. 验收标准

Phase 1 完成标准：

- [ ] Navigation Compose 导航图正常工作
- [ ] Cache 按 serverURL 隔离，切换 Server 不复用旧缓存
- [ ] 看板范围过滤 / 搜索 / 排序功能完整
- [ ] 待办逾期分组 + 状态过滤正确
- [ ] 完整任务编辑器（新建 + 编辑）所有字段可用
- [ ] 软删除 + 回收站 + 恢复功能完整
- [ ] Pull / Push 使用现有 Server API，协议无修改
- [ ] Push version 正确回写
- [ ] 一次性事件不重复消费
- [ ] 冲突列表可查看（只读）
- [ ] 无 Android-only 字段/状态/端点
- [ ] 无 Server / Windows / Swift / SQLite schema 变更
- [ ] 真机 LAN 同步验证通过（参照 `android-lan-sync-test.md`）
