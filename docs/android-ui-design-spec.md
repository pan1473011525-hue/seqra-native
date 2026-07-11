# Seqra Android UI Design Specification

> **版本**：1.0  
> **创建日期**：2026-07-11  
> **适用范围**：Seqra Android 客户端所有 UI 实现  
> **参考基线**：iOS 客户端、PRODUCT.md、SeqraTheme.kt、跨平台避雷清单 §10 Shell 滚动规则  

---

## 文档目标

本文档约束 Android 客户端 UI 实现。Android 必须与 iOS 保持：

- **信息结构一致** — 同一页面在两端展示相同信息层级
- **页面层级一致** — 导航深度、返回路径、入口位置一致
- **交互逻辑一致** — 操作结果、状态反馈、删除/恢复语义一致

但允许：

- Compose 实现方式不同（Material 3 组件 vs SwiftUI）
- Android 系统组件差异（DatePicker、BackHandler 等）

**不约束**：Kotlin 代码结构、ViewModel、Repository、数据模型。

---

## 第一章：整体设计原则

### 1.1 Seqra 品牌气质

来源于 `PRODUCT.md`：

> 简洁、轻快、可靠。核心气质应接近原生工具：安静、稳定、可重复使用，不做营销页式装饰。

### 1.2 UI 特征

| 特征 | 要求 | 禁止 |
|------|------|------|
| **风格** | Flat Glass — 平面低饱和卡片，细线分隔 | 大面积卡片堆叠、Material 默认 ElevatedCard |
| **圆角** | 10dp (sm) / 16dp (md) / 20dp (lg) — 克制 | 超过 20dp 的大圆角（pill 除外） |
| **阴影** | elevation = 0dp，用 1dp border 替代 | CardDefaults.cardElevation() > 0 的 Material 默认 |
| **颜色** | 低饱和蓝绿主色 `#167A72`，灰绿背景 `#F7FAF8` | 高饱和、大面积纯色、花哨渐变 |
| **信息密度** | 偏高 — 默认窗口下尽可能展示更多任务 | 大面积空白、单页只展示 2-3 条 |
| **动画** | 轻量 — 页面切换、列表出现、按钮反馈 | 弹跳、弹性、复杂过渡动画 |

### 1.3 反例

- 不要像营销落地页
- 不要像卡片堆砌的 SaaS 仪表盘
- 不要像拟物过重的玩具界面
- 避免表单和卡片控件挤压到读不清
- 避免大面积空白导致任务密度低

---

## 第二章：App Shell 规范

### 2.1 页面结构

```
┌─────────────────────────┐
│  Top Bar (固定 56dp)     │  不随内容滚动
├─────────────────────────┤
│                         │
│  Content Area           │  仅此区域滚动
│  (LazyColumn)           │
│                         │
├─────────────────────────┤
│  Bottom Navigation      │  固定 80dp
└─────────────────────────┘
```

### 2.2 滚动规则

引用 `cross-platform-development-pitfalls.md` §10：

- **Top Bar** — 固定，不随内容滚动
- **Bottom Navigation** — 固定
- **Content Area** — 仅此区域使用 `LazyColumn` 或 `verticalScroll`

### 2.3 实现方式

```kotlin
Scaffold(
    topBar = { /* TopAppBar */ },
    bottomBar = { /* NavigationBar */ },
) { padding ->
    LazyColumn(modifier = Modifier.padding(padding)) { /* content */ }
}
```

### 2.4 禁止

- 整个页面 `Column` + `verticalScroll` 导致 Top Bar 跟随滚动消失
- 在 Scaffold 外部手动拼装 Top Bar + Content + Bottom Nav

---

## 第三章：顶部导航规范

### 3.1 一级页面（Tab 页面）

Dashboard / Todo / Settings — 无返回按钮，仅标题。

### 3.2 二级页面（所有子页面）

格式：

```
┌──────────────────────────┐
│  ← 返回      页面标题     │
└──────────────────────────┘
```

要求：

- 使用 `TopAppBar` + `navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, ...) } }`
- 返回按钮垂直居中于 Top Bar
- 不允许单独悬浮返回按钮（FAB）
- 标题垂直居中

### 3.3 适用页面

| 页面 | 标题 |
|------|------|
| 设置 | "设置" |
| 今日任务 | "今日任务" |
| 任务统计 | "任务统计" |
| 回收站 | "回收站 (N)" |
| 同步 | "同步" |
| 任务详情 | "任务详情" |
| 新建任务 | "新建任务" |
| 编辑任务 | "编辑任务" |
| Canvas | "画布"（未来） |

---

## 第四章：Bottom Navigation

### 4.1 固定入口

三个主要入口，不可增减：

| 位置 | Tab | 图标 | 中文 |
|------|-----|------|------|
| 1 | Board | `Icons.Filled.SpaceDashboard` | 看板 |
| 2 | Todo | `Icons.Filled.TaskAlt` | 待办 |
| 3 | Settings | `Icons.Filled.Settings` | 设置 |

### 4.2 交互

- 选中态：图标 + 文字高亮（Primary 色）
- 未选中态：图标 + 文字灰色（Secondary 色）
- 点击当前 Tab 不重新创建页面（`launchSingleTop = true` + `restoreState = true`）
- 进入子页面时隐藏 Bottom Navigation

### 4.3 必须与 iOS 一致

- Tab 顺序
- Tab 数量
- Tab 语义（不能让 Android 多一个或少一个入口）

---

## 第五章：Task Card 规范

### 5.1 卡片结构

```
┌─────────────────────────────────┐
│  任务标题                 状态胶囊│
│  模块 · 优先级                   │
│  👤 负责人    📅 截止日期        │
│  ┌─────────────────────────┐   │
│  │ 备注内容（如有）          │   │
│  └─────────────────────────┘   │
└─────────────────────────────────┘
```

### 5.2 实现方式

使用 `Card` + 自定义样式（参考 `SeqraTaskCard`）：

```kotlin
Card(
    shape = RoundedCornerShape(SeqraRadius.lg),    // 20dp
    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),   // 无阴影
    border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.36f)),
)
```

### 5.3 状态胶囊

使用 `StatusPill` 组件 — 胶囊形状（`SeqraRadius.pill`），半透明背景 + 彩色文字：

| 状态 | 颜色 |
|------|------|
| 待开始 | `SeqraColors.info` (#2F6FA3) |
| 规划中 | `SeqraColors.warning` (#B26A00) |
| 推进中 | `Primary` (#167A72) |
| 已完成 | `SeqraColors.success` (#11845B) |

### 5.4 禁止

- 使用 Material 默认 `ElevatedCard`（有阴影）
- 使用 `ElevatedButton` 风格卡片
- 卡片圆角超过 20dp
- Android 自行设计卡片结构（必须以 iOS 模板为准）

---

## 第六章：按钮规范

### 6.1 按钮类型

| 类型 | 组件 | 颜色 | 用途 |
|------|------|------|------|
| 主要按钮 | `Button()` | Primary | 保存、确认、拉取/推送 |
| 次要按钮 | `OutlinedButton()` | Primary outline | 取消、配对、恢复 |
| 危险按钮 | `OutlinedButton(colors = ...error)` | Danger | 永久删除 |

### 6.2 统一规格

- 高度：Material 默认（约 48dp），不做自定义
- 圆角：`shapes.small`（10dp），继承 `SeqraTheme`
- Padding：Material 默认
- 字体：`labelLarge` + `FontWeight.SemiBold`

### 6.3 禁止

- 页面自行定义按钮样式
- 使用 `TextButton` 替代 `OutlinedButton` 做危险操作
- 按钮颜色硬编码

---

## 第七章：颜色规范

### 7.1 主题色板

来源：`SeqraTheme.kt`

**浅色模式**：

| Token | 值 | 用途 |
|-------|-----|------|
| Primary | `#167A72` | 主色、选中态、按钮 |
| On Primary | `#FFFFFF` | 主色上文字 |
| Secondary | `#5D6670` | 辅助文字、图标 |
| Background | `#F7FAF8` | 页面背景 |
| Surface | `#FFFFFF` | 卡片背景 |
| Surface Variant | `#E9F0ED` | 次要表面 |
| Outline | `#C9D7D2` | 边框、分割线 |

**语义颜色**：

| Token | 值 | 用途 |
|-------|-----|------|
| Success | `#11845B` | 已完成、已连接 |
| Warning | `#B26A00` | 规划中、检测中 |
| Danger | `#D34A4A` | 删除、错误、连接失败 |
| Info | `#2F6FA3` | 待开始 |

### 7.2 使用方式

```kotlin
MaterialTheme.colorScheme.primary      // 主色
MaterialTheme.colorScheme.secondary    // 辅助文字
MaterialTheme.colorScheme.background   // 背景
MaterialTheme.colorScheme.surface      // 卡片
SeqraColors.success                    // 成功
SeqraColors.warning                    // 警告
SeqraColors.danger                     // 危险
```

### 7.3 禁止

- 页面硬编码 `Color(0xFF...)`
- 使用 Material 默认色板（Indigo 等）替代 Seqra 色板
- 自定义新颜色不经过 Design Token

---

## 第八章：间距规范

### 8.1 间距系统

来源：`SeqraSpacing`

| Token | 值 | 用途 |
|-------|-----|------|
| xxs | 4dp | 图标与文字间距 |
| xs | 8dp | Chip 间距、小间距 |
| sm | 12dp | 行间距、面板内间距 |
| md | 16dp | 页面 padding、卡片 padding |
| lg | 20dp | 面板间距 |
| xl | 24dp | 大间距 |

### 8.2 使用方式

```kotlin
Modifier.padding(SeqraSpacing.md)
Arrangement.spacedBy(SeqraSpacing.sm)
```

### 8.3 禁止

- 随页面调整间距（页面级硬编码 `8.dp` 而不用 `SeqraSpacing.xs`）
- 使用非 4 倍数的间距值
- 使用 Material 默认 padding 值

---

## 第九章：页面规范

### 9.1 Dashboard（看板）

**参考 iOS**：首页结构。

**结构**：

```
┌──────────────────────────┐
│  序格            2026-07-11│  标题 + 日期
│                          │
│  [今日 0项] [待办 4项] [统计]│  快速操作卡片 (QuickActionCard)
│                          │
│  今日任务                 │  仅今日截止的任务
│  ┌─ 任务卡片 ─┐          │
│                          │
│  最近任务                 │  最近更新的 5 项任务
│  ┌─ 任务卡片 ─┐          │
│  ┌─ 任务卡片 ─┐          │
└──────────────────────────┘
```

**要求**：

- 空状态："暂无任务" + "点击右上角 + 创建第一个任务"
- 今日任务：过滤 `dueDate == today`
- 最近任务：按 `updatedAt` 降序取前 5 条

### 9.2 Todo（待办）

**参考 iOS**：待办列表。

**结构**：

```
┌──────────────────────────┐
│  待办                     │
│  [🔍 搜索框]              │
│  [全部] [未完成] [已完成]  │  状态过滤
│  [全部] [移动端] [同步]…  │  模块过滤（含计数）
│                          │
│  已逾期                   │  红色文字
│  ┌─ 任务卡片 ─┐          │
│  今天截止                 │
│  ┌─ 任务卡片 ─┐          │
│  明天截止                 │
│  ┌─ 任务卡片 ─┐          │
└──────────────────────────┘
```

**要求**：

- 搜索：模糊匹配标题、模块、备注
- 分组：已逾期 → 今天 → 明天 → 本周稍后 → 稍后
- 已逾期分组使用 `SeqraColors.danger` 红色
- 模块筛选 Chip 显示任务数量

### 9.3 Settings（设置）

**参考 iOS**：设置页面。

**结构**：

```
┌──────────────────────────┐
│  设置                     │
│  ┌─ 已配对电脑 ─┐        │  PairedComputerCard
│  │  地址 + 状态 + 测试  │
│  └──────────────┘        │
│  任务同步                  │
│  ─ 拉取任务       [拉取]  │
│  ─ 推送到电脑     [推送]  │
│  ─ 配对电脑       [配对]  │
│  数据                     │
│  ─ 同步状态       [查看]  │  → SyncScreen
│  ─ 回收站 1项     [查看]  │  → RecycleBinScreen
│  通用                     │
│  ─ 外观设置               │  占位
│  ─ 关于 Seqra v1.4.1     │  只读
└──────────────────────────┘
```

**要求**：

- 每行使用 `SettingsActionRow` 组件
- 分组标题使用 `titleMedium`
- 不可点击的行不传 `onAction`
- 外观设置：当前只读，Phase 2 接入主题切换

### 9.4 Today（今日任务）

**参考 iOS**：今日页面。

**结构**：

```
┌──────────────────────────┐
│  ← 返回      今日任务  [+] │
│                          │
│  今日暂无任务              │  空状态
│  创建新任务时将截止日期     │
│  设为今天                  │
│                          │
│  — 或 —                  │
│                          │
│  3 项今日任务              │
│  ┌─ 任务卡片 ─┐          │
│  ┌─ 任务卡片 ─┐          │
└──────────────────────────┘
```

**要求**：

- 过滤 `dueDate == LocalDate.now()` 的任务
- "+"按钮导航到新建任务页面
- 空状态引导用户创建

### 9.5 Summary（任务统计）

**参考 iOS**：统计页面。

**结构**：

```
┌──────────────────────────┐
│  ← 返回      任务统计      │
│                          │
│  [全部任务] [已完成] [进行中]│  统计卡片
│  [本周完成] [本月完成]      │
│                          │
│  最近完成                  │
│  ┌─ 任务名 · 完成日期 ─┐  │
│  ┌─ 任务名 · 完成日期 ─┐  │
└──────────────────────────┘
```

**要求**：

- 全部数据本地计算，不依赖 Server
- 周/月统计基于 `updatedAt` 字段（软上限）
- 最近完成：按 `updatedAt` 降序取前 10 项 `status == DONE` 的任务

### 9.6 Sync（同步）

**参考 iOS**：同步页面。

**结构**：

```
┌──────────────────────────┐
│  ← 返回        同步       │
│                          │
│  ┌─ 连接状态 ─┐          │
│  │  已连接 / 未连接       │
│  │  10.100.31.188:3100   │
│  └──────────────┘        │
│                          │
│  ┌─ 同步信息 ─┐          │
│  │  待推送: 4 项          │
│  │  最近拉取: 12:30      │
│  └──────────────┘        │
│                          │
│  [拉取]         [推送]    │
└──────────────────────────┘
```

**要求**：

- 连接状态使用 `SeqraColors.success` / `danger` 区分
- 仅做 UI 骨架，不修改同步协议
- 未配对时禁用拉取/推送按钮

---

## 第十章：动画规范

### 10.1 原则

轻量、功能性、不分散注意力。

### 10.2 允许

| 场景 | 方式 |
|------|------|
| 页面切换 | Navigation Compose 默认过渡（fade + slide） |
| 列表出现 | `LazyColumn` 默认项目动画 |
| 按钮反馈 | Material ripple 效果 |
| Snackbar | 默认滑入/滑出 |

### 10.3 禁止

- `AnimatedVisibility` 弹跳效果
- 自定义 `EnterTransition` / `ExitTransition` slide + scale 组合
- Lottie / 矢量动画
- 页面加载骨架屏动画

---

## 第十一章：与 iOS 对齐规则

### 11.1 优先级

```
iOS 页面结构
    ↓
Seqra 产品行为 (PRODUCT.md)
    ↓
Android Compose 实现
```

### 11.2 冲突处理

如果 Android Material 默认行为与 iOS 产品行为冲突：

| 场景 | 以谁为准 | 示例 |
|------|----------|------|
| 页面布局 | iOS | 设置页分组而不是 Material List |
| 信息层级 | iOS | 卡片字段顺序 |
| 操作语义 | iOS | 删除为软删除（deletedAt）不是物理删除 |
| 导航深度 | iOS | Tab 数量固定 3 个 |

### 11.3 允许的差异

| 领域 | Android 允许 | 原因 |
|------|-------------|------|
| 日期选择器 | Material3 DatePickerDialog | iOS DatePicker 无法在 Compose 中实现 |
| 返回交互 | 系统 Back 键 + TopAppBar 返回按钮 | Android 平台特性 |
| 字体 | 系统默认（非 SF Pro） | Android 使用 Roboto |
| 底部导航 | Material3 NavigationBar | 平台组件差异 |

---

## 第十二章：开发流程

### 12.1 新增页面流程

以后新增任何页面，必须按以下顺序：

```
1. 确认 iOS 对应页面（结构、字段、交互）
        ↓
2. 对照本文档确认布局结构（Shell / 导航 / 组件）
        ↓
3. 确认使用的组件规范（Card / Button / Spacing / Color）
        ↓
4. 编写 Compose 实现
        ↓
5. Codex 视觉验收
```

### 12.2 禁止

- 先写 UI 再对照规范调整
- 「想到什么页面 → Compose 随手搭 → 发现和 iOS 不像 → 返工」

### 12.3 Codex 精修顺序

后续 Codex 精修 Android 时，不要一次改全部页面。顺序：

1. **App Shell**（Top Bar、Bottom Nav、背景色）
2. **Dashboard**（快速操作卡片、今日/最近任务）
3. **Task Card**（卡片结构、状态胶囊）
4. **Todo**（搜索、筛选、分组）
5. **Settings**（设置行列表）
6. **Today / Summary**（剩余页面）

Shell 统一后，其余页面自然收敛。

---

## 附录 A：组件速查表

| 组件 | 文件 | 用途 |
|------|------|------|
| `SeqraTaskCard` | `ui/components/TaskComponents.kt` | 任务卡片 |
| `StatusPill` | `ui/components/TaskComponents.kt` | 状态胶囊 |
| `SeqraPanel` | `ui/components/SettingsComponents.kt` | 设置面板 |
| `SettingsActionRow` | `ui/components/SettingsComponents.kt` | 设置行 |
| `QuickActionCard` | `ui/dashboard/DashboardScreen.kt` | 快速操作卡片 |

## 附录 B：Design Token 速查表

| Token | 浅色值 | 用途 |
|-------|--------|------|
| `primary` | `#167A72` | 主色 |
| `background` | `#F7FAF8` | 页面背景 |
| `surface` | `#FFFFFF` | 卡片 |
| `outline` | `#C9D7D2` | 边框 |
| `success` | `#11845B` | 成功 |
| `warning` | `#B26A00` | 警告 |
| `danger` | `#D34A4A` | 危险 |
| `info` | `#2F6FA3` | 信息 |

| Token | 值 | 用途 |
|-------|-----|------|
| `SeqraRadius.sm` | 10dp | 按钮、小卡片 |
| `SeqraRadius.md` | 16dp | 中型圆角 |
| `SeqraRadius.lg` | 20dp | 卡片 |
| `SeqraRadius.pill` | 999dp | 胶囊 |

| Token | 值 | 用途 |
|-------|-----|------|
| `SeqraSpacing.xxs` | 4dp | 图标-文字 |
| `SeqraSpacing.xs` | 8dp | Chip 间距 |
| `SeqraSpacing.sm` | 12dp | 行间距 |
| `SeqraSpacing.md` | 16dp | 页面/卡片 padding |
| `SeqraSpacing.lg` | 20dp | 面板间距 |
| `SeqraSpacing.xl` | 24dp | 大间距 |

---

## 第十三章：UI 验收检查清单

任何新增页面或修改现有页面提交前必须逐项确认。

### Shell

- [ ] Top Bar 固定，不随页面滚动
- [ ] Bottom Navigation 固定
- [ ] 只有 Content Area 使用 `LazyColumn` 或 `verticalScroll`

### 页面结构

- [ ] 页面层级与 iOS 一致
- [ ] 一级页面（Tab 页面）无返回按钮
- [ ] 二级页面统一 `← 返回 + 标题`

### 卡片

- [ ] 使用 `SeqraTaskCard` 或规范组件（`SeqraPanel`）
- [ ] 无 Material 默认 `ElevatedCard`
- [ ] `elevation = 0.dp`，使用 `BorderStroke` 替代阴影
- [ ] 圆角使用 `SeqraRadius` Token（10/16/20dp）

### 颜色

- [ ] 无硬编码 `Color(0xFF...)`
- [ ] 使用 `MaterialTheme.colorScheme.*` 或 `SeqraColors.*`
- [ ] 状态颜色通过 `SeqraColors.success/warning/danger/info`

### 间距

- [ ] 使用 `SeqraSpacing` Token
- [ ] 不出现裸 `8.dp`、`16.dp` 等非 Token 值
- [ ] 间距为 4 的倍数

### 按钮

- [ ] 使用统一的 Button 类型（`Button` / `OutlinedButton`）
- [ ] 危险操作使用 `colors = ButtonDefaults.outlinedButtonColors(contentColor = SeqraColors.danger)`
- [ ] 不自行定义按钮样式

### 字体

- [ ] 使用 `MaterialTheme.typography.*`（已通过 `SeqraTypography` 定制）
- [ ] 不使用裸 `fontSize = 15.sp`

### Android ↔ iOS 对齐

逐项确认：

- [ ] 信息层级一致（字段顺序、分组）
- [ ] 操作入口一致（删除语义 = 软删除，不物理删除）
- [ ] 页面入口一致（Tab 数量固定 3 个）
- [ ] 导航深度一致

### 禁止事项

- [ ] 未自创页面结构（以 iOS 为准）
- [ ] 未自创卡片样式（使用 `SeqraTaskCard`）
- [ ] 未使用 Material 默认 Dashboard 风格
- [ ] 未使用大面积渐变
- [ ] 未使用超过 20dp 的大圆角（pill 除外）
- [ ] 未使用强阴影或花哨动画

---

> **使用方式**：提交 PR 前，将此清单复制到 PR 描述中逐项打勾。全部通过后合并。
