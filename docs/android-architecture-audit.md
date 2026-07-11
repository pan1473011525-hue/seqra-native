# Android 架构审计报告

> **审计日期**：2026-07-10  
> **审计范围**：Android 工程全量代码 + iOS 参考实现 + 跨平台避雷清单  
> **审计性质**：只读分析，不修改代码、不创建数据库迁移、不新增功能  
> **参考文档**：`android-feature-alignment-plan.md`、`cross-platform-development-pitfalls.md`

---

## 1. 当前 Android 技术栈

### 1.1 语言与构建

| 维度 | 当前值 | 评注 |
|------|--------|------|
| **语言** | Kotlin 100%（无 Java） | ✅ 纯 Kotlin，方向正确 |
| **AGP** | 8.7.3 | ✅ 较新 |
| **Kotlin** | 2.0.21 + Compose Plugin 2.0.21 | ✅ 较新，支持 Compose compiler plugin |
| **compileSdk / targetSdk** | 35 | ✅ 最新稳定版 |
| **minSdk** | 26（Android 8.0） | ✅ 合理覆盖面 |
| **Java 兼容** | 17 | ✅ 现代 Java，适合 Kotlin 协程 |
| **版本号** | 1.4.1 / versionCode 1 | ⚠️ versionCode 应与版本号同步增长 |
| **构建输出** | APK（debug/release）→ 自动复制到 `安装包/` | — |

### 1.2 Compose / UI 框架

| 维度 | 当前值 | 评注 |
|------|--------|------|
| **UI 框架** | Jetpack Compose + Material 3 | ✅ 主流选择 |
| **BOM** | compose-bom:2024.12.01 | ✅ 较新 |
| **Icons** | material-icons-extended | ✅ 图标丰富 |
| **Preview** | ui-tooling-preview (release) | ✅ |
| **主题** | 自定义 `SeqraTheme`，支持 light/dark | ⚠️ 仅跟随系统，无手动切换 |
| **Material 组件** | Card、FilterChip、AssistChip、Button、OutlinedTextField、AlertDialog、Snackbar、NavigationBar | ✅ 覆盖面够用 |
| **动画** | 无 | ❌ 缺失过渡动画 |

### 1.3 网络层

| 维度 | 当前值 | 评注 |
|------|--------|------|
| **HTTP 库** | OkHttp 4.12.0 | ✅ 成熟稳定 |
| **超时配置** | connect 8s / read 15s | ✅ 对局域网合理 |
| **异步方式** | `suspendCancellableCoroutine` + OkHttp `enqueue` | ⚠️ 实现正确但略显原始；推荐 Retrofit 或 Ktor client |
| **JSON 解析** | `org.json.JSONObject` / `JSONArray` | ⚠️ 无类型安全，手写 parse/serialize 易出错 |
| **错误处理** | `runCatching { JSONObject(text) }` + 手动 instanceof 检查 | ⚠️ 没有统一错误模型 |
| **Base URL** | 手动拼接 `$serverUrl/api/v1/...` | ⚠️ 建议抽取 `SeqraApi` interface |
| **Interceptor** | 无 | ⚠️ 无日志、无重试、无认证头 |

**API 端点覆盖**：
| 端点 | 已实现 |
|------|--------|
| `GET /health` | ✅ |
| `GET /api/v1/tasks?includeDeleted=1` | ✅ |
| `POST /api/v1/sync/push` | ✅ |
| `POST /api/v1/daily-task-placements` | ❌ |
| `DELETE /api/v1/daily-task-placements/:id` | ❌ |
| `PATCH /api/v1/daily-task-placements/reorder` | ❌ |
| `POST /api/v1/pairing/verify` | ❌ |

### 1.4 本地存储

| 维度 | 当前值 | 评注 |
|------|--------|------|
| **持久化方案** | Jetpack DataStore Preferences | ⚠️ 只适合键值配置，不适合结构化数据 |
| **任务存储** | 单 key `task_snapshot_json`（全量 JSON） | ❌ 无查询能力、大任务量性能差、并发写不安全 |
| **配置存储** | 同 DataStore：`server_url` / `device_id` | ✅ 配置用途合理 |
| **文件分离** | 配对信息 + 任务数据同文件 | ⚠️ 单点故障风险 |
| **迁移策略** | 无 | ❌ schema 变更时无路可走 |
| **编码** | 自写 `TaskSnapshotCodec`（JSONObject） | ⚠️ 手写序列化，字段名不一致（camelCase vs snake_case） |
| **Mock 数据** | `MockTasks.tasks` 硬编码 4 条 | ✅ 开发阶段可接受 |

### 1.5 架构模式

| 维度 | 当前值 | 评注 |
|------|--------|------|
| **架构** | MVVM（单 ViewModel） | ✅ 方向正确 |
| **ViewModel** | `AndroidViewModel` via `viewModels()` | ✅ 标准做法 |
| **状态管理** | 单 `SyncUiState` data class + `MutableStateFlow` | ⚠️ 扁平化，随功能增长会膨胀 |
| **状态组合** | `combine(pairingInfo, localState, tasks)` | ✅ 响应式组合 |
| **Repository** | `TaskRepository` + `PairingRepository` | ✅ 分层合理 |
| **依赖注入** | 直接在 ViewModel 中 `new` 实例化 | ⚠️ 无 DI 容器，测试困难 |
| **错误处理** | `runCatching` + `onFailure` 设置 `lastError` | ⚠️ 无 sealed class 错误模型 |
| **Lifecycle** | `viewModelScope` | ✅ 正确 |
| **StateFlow sharing** | `WhileSubscribed(5_000)` | ✅ 有 5 秒缓冲 |

### 1.6 导航

| 维度 | 当前值 | 评注 |
|------|--------|------|
| **方案** | 手动 `selectedTab` + `selectedTaskId` 状态 | ⚠️ 无 Navigation Compose |
| **底部导航** | `NavigationBar` + 3 Tab | ✅ 视觉效果正确 |
| **返回栈** | `BackHandler` × 2 | ⚠️ 仅支持一层详情回退 |
| **详情页** | `if (detailTaskId != null) { TaskDetailScreen(...) }` | ❌ 非标准导航，无返回动画、无 savedStateHandle、无法深层链接 |
| **子页面** | 完全缺失 | ❌ 回收站、冲突解决等无法跳转 |
| **进程死亡恢复** | `rememberSaveable` | ⚠️ 仅 UI 状态，无 ViewModel SavedStateHandle |

### 1.7 依赖清单总览

```
androidx.activity:activity-compose:1.9.3           # Activity Compose 集成
androidx.compose.material3:material3                 # Material 3
androidx.compose.material:material-icons-extended    # 图标扩展
androidx.compose.ui:ui                               # Compose UI 核心
androidx.compose.ui:ui-tooling-preview               # 预览
androidx.datastore:datastore-preferences:1.1.1       # DataStore
androidx.lifecycle:lifecycle-runtime-compose:2.8.7   # Lifecycle Compose
androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7 # ViewModel Compose
com.squareup.okhttp3:okhttp:4.12.0                   # HTTP 客户端
```

**未使用但应评估**：
- `androidx.navigation:navigation-compose` — 导航
- `androidx.room:room-*` — 本地数据库
- `com.squareup.moshi:moshi` 或 `kotlinx.serialization` — 类型安全 JSON
- `com.squareup.retrofit2:retrofit` — HTTP 层简化
- `com.google.dagger:hilt-android` — 依赖注入
- `androidx.work:work-runtime-ktx` — 后台任务（通知）
- `androidx.camera:camera-*` — QR 扫描

---

## 2. 当前已有功能逐项对照

### 2.1 首页 / 看板

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 周期选择：周/月/季度/全览，选中后实际过滤任务 | `BoardRange` enum 存在，4 个 chip 可切换，但**不过滤任务** — 始终显示全部 | 🔴 **核心功能缺失**：chip 纯装饰 |
| 周期副标题显示日期范围（如 "3/24 - 3/30"） | 硬编码 "6/29 - 7/5" | 🔴 **硬编码** |
| 完成状态过滤：未完成/已完成 | 无 | 🔴 **缺失** |
| 排序：按截止日期/优先级/状态 | 排序图标按钮存在，`onClick = {}` | 🔴 **死按钮** |
| 搜索：标题/模块/负责人/便签 | 搜索图标按钮存在，`onClick = {}` | 🔴 **死按钮** |
| "+" → 完整 `TaskEditorView`（所有字段可编辑） | "+" → `addDraftTask()` 创建固定文案草稿 | 🔴 **无完整编辑** |
| 空态："这个周期暂无任务" | 无 | 🟡 缺失 |
| 卡片含优先级色条（accent bar） | 卡片左侧无 accent bar | 🟡 视觉差异 |
| 卡片含完成状态 pill | ✅ `StatusPill` 存在 | ✅ |
| 卡片含模块·负责人·日期行 | ✅ 存在 | ✅ |
| 卡片含便签预览 | ✅ 存在 | ✅ |
| 卡片点击 → 详情 Sheet | ✅ 点击 → 详情页 | ✅ |
| 卡片滑动删除/编辑 | 无 | 🔴 缺失 |

### 2.2 待办任务

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 状态过滤：全部/规划中/推进中 | 全部/推进中/已完成（3 chip） | 🟡 Android 缺少"规划中"独立过滤，多了"已完成" |
| 分组：已逾期/今天截止/明天截止/本周稍后/以后 | 今天截止/明天截止/本周稍后/稍后（4 组） | 🟡 缺少"已逾期"，拆分逻辑略有差异 |
| 逾期任务红色警示 | 无逾期样式区分 | 🟡 视觉缺失 |
| 滑动操作（删除/编辑） | 无 | 🔴 缺失 |
| 添加按钮 | 无 | 🟡 缺失 |

### 2.3 今日任务（Daily Board）

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 独立"今日"页面，日期导航 | 无 | 🔴 **完全缺失** |
| `daily_task_placements` 数据模型 | 无 | 🔴 **完全缺失** |
| 「添加到今日」从未完成任务选择 | 无 | 🔴 **完全缺失** |
| 「移除」soft-delete placement | 无 | 🔴 **完全缺失** |
| placement 排序 | 无 | 🔴 **完全缺失** |
| `DailyPlacementStore` + `MutationStore` | 无 | 🔴 **完全缺失** |
| 任务总结页（统计+分组+复制） | 无 | 🔴 **完全缺失** |

### 2.4 任务详情与编辑

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 完整编辑：标题/模块/负责人/日期/优先级/状态/颜色/便签 | **只读**显示所有字段，仅状态和便签可编辑 | 🔴 **大部分字段不可编辑** |
| 快速编辑：状态 chips + 便签 + "应用调整" | ✅ 状态 chips + 便签 + "应用调整" | ✅ |
| 模块选择器（picker） | 纯文本显示 | 🟡 缺失选择器 |
| 日期选择器（DatePicker） | 纯文本显示 | 🔴 缺失 DatePicker |
| 优先级选择器（chip 组） | 纯文本显示 | 🔴 缺失 |
| 颜色选择器（6 色 grid） | 无 | 🟡 缺失 |
| "编辑完整信息" 按钮 | 无 — 完整信息面板是只读的 | 🔴 缺失 |
| 删除任务 | 无 | 🔴 缺失 |
| 新建任务 → `PENDING_CREATE` | "+" 创建草稿 → `PENDING_CREATE` ✅ | ✅ |

### 2.5 Server 同步

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 拉取：全量替换本地任务 | ✅ 全量替换 + 缓存 DataStore | ✅ |
| 拉取解析 `daily_task_placements` | ❌ 不解析 | 🔴 **数据丢失** |
| 拉取解析 `modules` | ❌ 不解析 | 🔴 **数据丢失** |
| 推送：`pending` 任务 → `/api/v1/sync/push` | ✅ `needsPush()` 筛选 + push | ✅ |
| 推送 accepted 回写 version | ⚠️ `applyPushResult` 会用 server task 替换，但 `accepted` 无 task 对象时不更新 version | 🟡 逻辑有缺陷 |
| `PendingUpdateQueue` | 无 — 编辑直接入主列表，标记 `PENDING_UPDATE` | 🟡 iOS 有独立队列更健壮 |
| `PendingDeleteQueue` | 无 — 无删除功能 | 🔴 缺失 |
| `PendingConflictQueue` | 无 | 🔴 缺失 |
| Push 失败重试 | 无 | 🟡 缺失 |
| 启动时自动拉取 | 无（仅恢复缓存） | 🟡 缺失 |
| 同步冲突检测 | 无 | 🔴 缺失 |
| 同步冲突 UI | 设置显示「同步冲突: 无」，不可点击 | 🔴 死链接 |
| 连接健康持续监控 | 仅手动"测试连接" | 🟡 缺失 |
| 同步状态生命周期 | `PENDING_*` → push → `SYNCED` / `CONFLICT` ✅ | ✅ 基础流转正确 |

### 2.6 设备配对

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 配对：保存 serverURL + deviceId | ✅ 手动 IP+端口输入 + 保存到 DataStore | ✅ |
| 二维码扫描配对 | ❌ | 🟡 Phase 3 |
| 连接测试 | ✅ `/health` | ✅ |
| 连接状态 chip（已连接/离线/未连接） | ✅ `ConnectionStatus` enum + chip | ✅ |
| 取消配对 | ❌ | 🟡 缺失 |
| 自动发现（Bonjour/mDNS） | ❌ | 🟡 Phase 3 |

### 2.7 设置

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 配对电脑卡片 + 状态 | ✅ 完整实现 | ✅ |
| 拉取任务按钮 | ✅ | ✅ |
| 推送按钮 + pending 计数 | ✅ "有 N 项本地修改待推送" | ✅ |
| 配对按钮 | ✅ 弹出对话框 | ✅ |
| 回收站页面 | 仅显示 `deletedTasks.size` 计数，不可点击 | 🔴 **死链接** |
| 冲突解决页面 | 仅显示「无」，不可点击 | 🔴 **死链接** |
| 外观设置（手动切换主题） | 显示「跟随系统，后续接入」，不可点击 | 🔴 **死链接** |
| 通知设置页面 | 无 | 🔴 **缺失** |
| 关于页面 | 无 | 🟡 缺失 |

### 2.8 回收站

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 软删除任务列表 | `deletedTasks` 计算属性存在，但无 UI | 🔴 **无列表页面** |
| 恢复任务 | 无 | 🔴 **缺失** |
| 永久删除 | 无 | 🔴 **缺失** |
| 滑动操作 | 无 | 🔴 **缺失** |
| 15 天自动清理 | 无 | 🟡 缺失 |

### 2.9 通知

| iOS 行为 | Android 现状 | 差距 |
|----------|-------------|------|
| 同步结果通知 | 无 | 🔴 **缺失** |
| 截止日期提醒（9am） | 无 | 🔴 **缺失** |
| 通知权限管理 | 无 | 🔴 **缺失** |

---

## 3. 基础设施评估

### 3.1 是否需要重构目录？

**当前结构**：
```
com.seqra.mobile/
├── MainActivity.kt
├── viewmodel/SeqraViewModel.kt
├── data/
│   ├── model/TaskModels.kt
│   ├── remote/SeqraApiClient.kt
│   ├── repository/TaskRepository.kt
│   ├── repository/PairingRepository.kt
│   ├── local/SettingsDataStore.kt
│   └── local/TaskSnapshotCodec.kt
├── ui/
│   ├── board/BoardScreen.kt
│   ├── todo/TodoScreen.kt
│   ├── settings/SettingsScreen.kt
│   ├── detail/TaskDetailScreen.kt
│   ├── components/TaskComponents.kt
│   ├── components/SettingsComponents.kt
│   └── theme/SeqraTheme.kt
└── navigation/SeqraTab.kt
```

**评估**：✅ 目录结构合理，分层清晰。不需要重构。

**建议微调**（Phase 2 引入 Room 时）：
- 新增 `data/local/dao/` — Room DAO
- 新增 `data/local/entity/` — Room Entity
- 新增 `data/local/converter/` — 类型转换器
- 新增 `data/remote/dto/` — API DTO
- 新增 `ui/daily/` — 今日任务页面
- 新增 `ui/summary/` — 任务总结页面
- 新增 `ui/editor/` — 完整任务编辑页面

### 3.2 是否需要 Room？

**结论**：🟡 **Phase 2 必须引入，Phase 1 可延后但建议尽快。**

| DataStore JSON 快照 | Room SQLite |
|---------------------|-------------|
| ❌ 无查询能力（全量加载→内存过滤） | ✅ SQL 查询，支持索引 |
| ❌ 大任务量（>200）性能线性下降 | ✅ 常量时间分页 |
| ❌ 单 key 全量读写，并发安全风险 | ✅ 事务 + 原子写入 |
| ❌ 无迁移机制 | ✅ 版本化 migration |
| ❌ 配对信息与任务数据同文件 | ✅ 分离 table |
| ✅ 零依赖，快速迭代 | ❌ 需要 schema 定义 |

**当前 DataStore JSON 的软上限**：约 500 条任务时 `task_snapshot_json` 接近 DataStore 单 key 上限（约 1MB）。正常使用时短期内不会触发，但缺乏扩展性。

**Room 引入时机**：建议在 Phase 1 完成后（实现完整编辑 + 回收站 + 队列），Phase 2 开始前引入。这避免了在功能快速迭代期维护 schema migration。

### 3.3 是否需要 Repository 层？

**结论**：✅ **已存在，基本合理，需要增强。**

| 当前 | 建议 |
|------|------|
| `TaskRepository` — CRUD + push/pull + snapshot | ✅ 保留，扩展 delete/restore/conflict 方法 |
| `PairingRepository` — 配对信息 + health | ✅ 保留 |
| 缺失 `DailyPlacementRepository` | 🔴 Phase 2 新增 |
| 缺失 `ModuleRepository` | 🟡 Phase 1/2 新增 |
| 缺失 `ConflictRepository` | 🟡 Phase 2 新增 |
| 缺失 `BackupRepository` | 🟢 Phase 3 |

**关键问题**：`TaskRepository` 当前将 push/pull 作为 repository 方法。这在 Android 架构中不典型 — 通常 repository 只负责本地数据，同步逻辑在更高层（ViewModel 或专用 SyncManager）。但在 Seqra 的局域网同步场景中，repository 直连 API 是可接受的简化，不需要为抽象而抽象。

### 3.4 是否需要 ViewModel 拆分？

**结论**：🟡 **Phase 2 建议拆分，Phase 1 单 ViewModel 可接受。**

| 当前 `SeqraViewModel` | 问题 |
|----------------------|------|
| 单 ViewModel 承载所有 UI 状态 | `SyncUiState` 已 14 字段，增长趋势明显 |
| 配对逻辑 + 同步逻辑 + 任务 CRUD 混在一起 | 测试困难，职责不清 |
| `serverInput` / `lastHealth` / `lastError` 等瞬时 UI 状态与持久状态混杂 | 状态模型不纯 |

**建议拆分**（Phase 2）：
```
SeqraViewModel (保留，做协调)
├── PairingViewModel (配对状态 + 操作)
├── BoardViewModel (看板过滤/排序/搜索)
├── TodoViewModel (待办分组/过滤)
├── TaskDetailViewModel (编辑状态)
└── SettingsViewModel (冲突/回收站/通知)
```

**Phase 1 不改**：单 ViewModel 在当前功能量下工作正常，且拆分本身有风险（状态同步、事件传递）。

### 3.5 StateFlow 使用评估

**结论**：✅ **基本正确，有一个已知陷阱。**

**正确用法**：
- `MutableStateFlow` + `StateFlow` 组合 ✅
- `combine` 合并多个 flow ✅
- `WhileSubscribed(5_000)` 防止旋转屏幕重建 ✅
- `viewModelScope.launch` ✅

**已知陷阱**：
1. **`feedbackMessage` 的消费模式有重复显示风险**：`LaunchedEffect(state.feedbackMessage)` 在 tab 切换时可能重复触发 snackbar。当前用 `clearFeedbackMessage()` 手动清除来缓解，但不是根治方案。建议改用 `Channel<UiEvent>` + `receiveAsFlow()` 的单次消费模式。

2. **`_tasks` StateFlow 在 `TaskRepository` 中**：ViewModel 通过 `taskRepository.tasks` 访问。这种跨对象的 Flow 暴露是合理的，但要注意 `saveSnapshot()` 在每次更新后同步调用 DataStore 写 — 这是正确的（pull/push 是低频操作）。

### 3.6 Navigation 评估

**结论**：🔴 **Phase 1 应引入 Navigation Compose，否则无法实现回收站、冲突解决等子页面。**

**当前问题**：
- `if (detailTaskId != null)` 不是真正的导航 — 没有返回栈、没有过渡动画、没有 SavedStateHandle
- 设置页子页面（回收站、冲突解决、外观、通知、关于）全部无法实现
- `BackHandler` 两段式处理脆弱

**引入 Navigation Compose 建议**（Phase 1）：

```
NavHost {
    composable("main") { MainScreen(tabs: Board/Todo/Settings) }
    composable("task/{taskId}") { TaskDetailScreen(...) }
    composable("task/new") { TaskEditorScreen(mode: NEW) }
    composable("task/{taskId}/edit") { TaskEditorScreen(mode: EDIT) }
    composable("settings/recycle-bin") { RecycleBinScreen(...) }
    composable("settings/conflicts") { ConflictResolutionScreen(...) }
    composable("settings/appearance") { AppearanceScreen(...) }
    composable("settings/notifications") { NotificationSettingsScreen(...) }
    composable("settings/about") { AboutScreen(...) }
    composable("daily") { DailyBoardScreen(...) }  // Phase 2
    composable("summary") { SummaryScreen(...) }   // Phase 2
}
```

**风险**：Navigation Compose 引入有一定学习曲线和样板代码。但对于一个需要多个子页面的应用来说，没有导航框架的成本更高。

---

## 4. 代码质量评估

### 4.1 亮点

- ✅ 纯 Kotlin + Compose 全声明式 UI
- ✅ `SeqraTask` 数据模型字段完整，与 Mac/iOS 对齐
- ✅ `TaskSyncStatus` 枚举覆盖所有同步状态
- ✅ `needsPush()` 扩展函数正确实现
- ✅ JSON 序列化/反序列化（`SeqraApiClient` + `TaskSnapshotCodec`）双向覆盖所有字段
- ✅ Push payload 正确处理 `deletedAt` tombstone 和正常任务两种格式
- ✅ `applyPushResult` 正确处理 accepted/rejected 分支
- ✅ 中文 enum 值（待开始/规划中/推进中/已完成）与所有平台一致
- ✅ 日期使用 `yyyy-MM-dd` 格式（ISO_LOCAL_DATE），避免时区偏移
- ✅ `SeqraTheme` 品牌色板完整（蓝绿主色）
- ✅ Panel 组件抽象和 SettingActionRow 复用良好
- ✅ `rememberSaveable` 保护 UI 状态跨配置变更

### 4.2 技术债务

| 问题 | 严重度 | 修复时机 |
|------|--------|----------|
| JSON 解析无类型安全（org.json） | 🟡 中等 | Phase 2（引入 Moshi/kotlinx.serialization） |
| OkHttp 手写 enqueue 而非 Retrofit/Ktor | 🟡 中等 | Phase 2 |
| 无 Navigation Compose | 🔴 阻塞 | Phase 1 引入 |
| DataStore JSON 快照无查询 | 🟡 中等 | Phase 2（Room 迁移） |
| 单 ViewModel 膨胀趋势 | 🟡 低 | Phase 2 拆分 |
| 无 DI 容器 | 🟡 低 | Phase 2（Hilt） |
| feedbackMessage 可能重复消费 | 🟡 低 | Phase 1 修复 |
| Pull 不解析 `daily_task_placements` | 🔴 数据丢失 | Phase 2 |
| Pull 不解析 `modules` | 🔴 数据丢失 | Phase 1 |
| Push accepted 无 task 时不更新 version | 🟡 中等 | Phase 1 |
| versionCode=1 不与 versionName 同步 | 🟢 低 | 发布前 |
| AndroidManifest 无 `ACCESS_NETWORK_STATE` | 🟢 低 | Phase 2（网络状态检测） |
| 无 ProGuard/R8 规则 | 🟢 低 | Release 前 |

### 4.3 与跨平台避雷清单对照

引用 `docs/cross-platform-development-pitfalls.md` 的规则，检查 Android 是否有类似陷阱：

| 规则 | Android 适用性 | 状态 |
|------|---------------|------|
| §1 数据目录与数据库路径 | Android 数据目录由系统管理，不涉及 | ✅ 不适用 |
| §2 平台路径差异 | Android Context 路径 API 自动处理 | ✅ 不适用 |
| §6 Client/Server 数据源隔离 | Android 不运行 LAN Server，无此问题 | ✅ 不适用 |
| §7 **同步边界**（Task/Module/Daily → LAN；Canvas → 本地） | Android 同样必须遵守 | ✅ 当前无 Canvas 代码 |
| §8 **syncStatus 能力边界** | `PENDING_*` 机制已实现，但无离线队列 | ⚠️ 需补充队列 |
| §9 UI 统计口径（activeTasks vs visibleTasks） | `activeTasks = deletedAt == null` ✅ | ✅ |
| §11 Canvas 规则 | Android 无 Canvas | ✅ |
| §14 调试原则 | 无日志系统 | 🟡 建议引入 Timber |

---

## 5. 开发建议：继续开发还是基础重构？

### 结论：✅ **继续在当前代码基础上开发，不需要基础重构。**

### 5.1 理由

1. **架构骨架正确**：MVVM + Repository + StateFlow + Compose 的分层清晰，没有结构性缺陷。
2. **数据模型完整**：`SeqraTask` 字段与 Mac/iOS/Server 协议全部对齐，同步元数据透传完整。
3. **同步基础回路可用**：pull → 展示 → 编辑 → push 的闭环已经跑通。
4. **代码量可控**：约 1,200 行 Kotlin（不含空行/import），重构成本远高于增量开发。
5. **风险低**：当前没有数据库迁移、没有复杂的生命周期问题、没有跨进程通信。

### 5.2 需要做的最小改动（Phase 1 期间）

| 改动 | 性质 | 原因 |
|------|------|------|
| **引入 Navigation Compose** | 新增依赖 | 子页面（回收站、冲突、编辑）必须依赖导航 |
| 实现 Board 日期过滤逻辑 | 增量 | 填充已有 chip 的功能 |
| 实现搜索/排序 | 增量 | 填充已有按钮的功能 |
| 实现完整任务编辑器 | 新增 screen | 替代 `addDraftTask()` |
| 实现删除 + 回收站 | 增量 | 利用已有 `deletedAt` 字段 |
| 解析 pull 中的 `modules` | 增量 | `fetchTasks()` 响应中忽略的字段 |
| 修复 push version 回写 | 修复 | `applyPushResult` 逻辑缺陷 |

### 5.3 Phase 2 需要做的架构演进

| 改动 | 性质 |
|------|------|
| DataStore JSON → Room SQLite | 数据层迁移 |
| 引入 Moshi 或 kotlinx.serialization | JSON 层替换 |
| 引入 Hilt | DI 容器 |
| 拆分 ViewModel | 架构整理 |
| 新增 `DailyPlacement` 全套 | 新功能 + 新数据模型 |
| 引入 WorkManager | 通知调度 |

### 5.4 不建议做的事

- ❌ 不要在 Phase 1 引入 Room（先跑通功能闭环，数据量不构成瓶颈）
- ❌ 不要用 Retrofit 重写网络层（OkHttp 手写在当前规模下够用，Phase 2 再升级）
- ❌ 不要拆分 ViewModel（当前单 VM 够用，拆分为时尚早）
- ❌ 不要引入 Hilt（Phase 1 功能密集，DI 收益不抵复杂度成本）
- ❌ 不要支持多设备/多 Server（当前产品阶段单 Server 够用）
- ❌ 不要实现 Canvas（iOS 也没有，产品边界明确）

---

## 6. Android 开发约束

> Android 端所有开发必须遵守以下硬性约束。违反任一条 = 必须回退。

### 6.1 必须遵守（MUST）

| # | 约束 | 来源 | 说明 |
|---|------|------|------|
| C.1 | **Mac/iOS 数据模型** | `windows-mac-data-protocol-audit.md` §2 | `SeqraTask` 所有字段必须与 Mac `tasks` 表对齐，不可增减语义字段。中文 enum 值不可改。 |
| C.2 | **Sync 边界** | `cross-platform-development-pitfalls.md` §7 | LAN Sync 只负责 Task / Module / Daily Board placement。Canvas 和本地设置不进入 Server。 |
| C.3 | **Canvas 本地化规则** | `cross-platform-development-pitfalls.md` §11 | Canvas 是设备级个人创作空间。Android 不实现 Canvas，更不可将其接入 LAN / JSON 导入导出 / 冲突解决。 |
| C.4 | **跨平台避雷清单** | `cross-platform-development-pitfalls.md` | 日期 `yyyy-MM-dd` 不可用时区偏移切割、模块以名称字符串关联任务、软删除用 `deletedAt` tombstone、模块统计用 `activeTasks` 不受筛选干扰。 |
| C.5 | **Server 协议** | `windows-mac-data-protocol-audit.md` | API 端点、请求格式、响应格式必须与现有 Server 实现完全一致。不可新增自定义 endpoint。 |
| C.6 | **开发环境** | 用户指定 | Android 后续主要在 **macOS 环境**开发。构建流程、路径、编码假设需兼容 macOS。 |
| C.7 | **版本乐观锁** | iOS `SyncService` | Push 必须带 `version`，accepted 结果必须回写 server 返回的新 version。`clientVersion ≠ serverVersion` → 冲突。 |
| C.8 | **同步状态生命周期** | iOS `TaskSyncStatus` | `PENDING_CREATE → push → SYNCED`，`PENDING_UPDATE → push → SYNCED`，`PENDING_DELETE → push → (tombstone accepted)`，rejected → `CONFLICT`。不可跳过中间状态。 |

### 6.2 禁止（MUST NOT）

| # | 禁止项 | 原因 | 后果 |
|---|--------|------|------|
| F.1 | **自定义新的任务模型** | 数据模型必须与 Mac/iOS/Server 三端一致 | 数据不一致 → 同步断裂 → 三端无法互通 |
| F.2 | **自定义新的同步协议** | 同步协议由 Server 定义，三端共享 | Android 特化协议 → 无法与 Mac/iOS 互操作 |
| F.3 | **Android 独立数据结构** | 不可定义 Android-only 的字段、表、JSON 格式 | 导出/导入/备份无法跨平台使用 |
| F.4 | **Canvas 进入同步** | `cross-platform-development-pitfalls.md` §7、§11 | Canvas 是设备本地数据，不同步是产品边界。绕过即为数据泄露。 |
| F.5 | **修改 Server API** | Server 是 Mac/iOS/Windows/Android 共享基础设施 | Android 特化 API → 破坏已有平台 |
| F.6 | **时区偏移的日期处理** | `cross-platform-development-pitfalls.md` §14 | `toISOString().slice(0,10)` 在 UTC± 边界会产生日期偏移。必须用本地日期格式 `yyyy-MM-dd`。 |
| F.7 | **硬编码 macOS 路径** | `cross-platform-development-pitfalls.md` §1、§2 | Android 开发环境可能是 macOS，但 APK 运行在 Android。路径假设不可跨平台。 |
| F.8 | **在 Phase 1 引入重量级依赖** | 审计结论 §5.4 | Room/Hilt/Retrofit 在功能闭环未跑通前引入会增加复杂度而不增加产出。 |

---

## 7. 总结

| 维度 | 评分 | 说明 |
|------|------|------|
| **技术栈选择** | ⭐⭐⭐⭐⭐ | Kotlin + Compose + OkHttp + DataStore，成熟可靠 |
| **架构健康度** | ⭐⭐⭐⭐ | MVVM 分层清晰，缺少 Navigation 但不影响核心功能 |
| **代码质量** | ⭐⭐⭐⭐ | 手写 JSON 略显原始但正确，同步逻辑仔细 |
| **iOS 对齐度** | ⭐⭐ | 基础同步可用，但看板/编辑/删除/今日/回收站大面积缺失 |
| **可扩展性** | ⭐⭐⭐ | DataStore JSON 有天花板，Phase 2 需要 Room |
| **开发效率** | ⭐⭐⭐⭐ | 代码量小、结构清晰，增量开发成本低 |

**建议**：Phase 1 增量补齐看板交互 + 完整编辑 + 删除/回收站 + Navigation Compose，约 2 周工作量。Phase 2 引入 Room + Daily Board + 冲突解决 + 通知，约 3-4 周。不建议推倒重来。
