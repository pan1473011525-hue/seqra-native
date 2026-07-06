# Seqra / 序格 Mac 端长期功能开发指导文档

## 今日任务看板 + 任务总结模块

> 用途：本文件专门约束 **Mac 端** 的长期开发方向。  
> 建议路径：`docs/ai/MAC_FEATURE_GUIDE_DAILY_BOARD_AND_SUMMARY.md`  
> 执行方式建议：**DeepSeek 负责主开发，ChatGPT 负责审查，Codex 负责兜底 debug / 构建修复。**  
> 注意：Mac 端是主工作台，完整编辑和管理能力在此端。必须分阶段执行，每阶段完成后由用户实测，再进入下一阶段。

---

## 0. 开发协作模式

```text
DeepSeek：Mac 端主开发执行
ChatGPT：阶段规划、需求审查、结果复盘、下一步指令整理
Codex：兜底 debug、构建失败修复、局部问题排查
用户：实测体验、确认方向、决定是否进入下一阶段
```

### 0.1 DeepSeek 每轮必须输出

```text
1. 修改了哪些文件
2. 新增了哪些数据结构
3. 新增了哪些 UI
4. 是否修改同步逻辑
5. 是否修改业务逻辑
6. 构建结果
7. 需要用户实测的点
8. 是否自动 commit
```

默认要求：

```text
不要自动 commit，等用户确认。
```

---

## 1. Mac 端已完成能力

### 1.1 今日任务看板

| 功能 | 状态 | 说明 |
|------|------|------|
| 侧边栏入口 | ✅ | 「工作辅助」分组 → 「今日任务」 |
| 日期切换 | ✅ | [<] [日期] [>] 箭头快速切换 |
| 日期选择 | ✅ | 点击日期按钮弹出日历选择器 |
| 添加任务到今日 | ✅ | 从现有任务弹窗选择加入 |
| 从今日移除 | ✅ | hover 浮现 × 按钮 + 确认弹窗 |
| 移除后重新添加 | ✅ | 恢复 soft-deleted placement |
| 拖拽排序 | ✅ | 按日期独立保存 sort_order |
| 卡片点击编辑 | ✅ | 复用现有 EditTaskView |
| 便签摘要显示 | ✅ | 右侧便签区最大 2 行 |
| 卡片颜色继承 | ✅ | noteColor.signal 色条 + noteColor 3 层背景 |
| 事务化添加 | ✅ | findPlacement + 恢复/插入/重复判断 |
| SQLITE_CONSTRAINT 映射 | ✅ | duplicatePlacement 而非 stepFailed |
| 空状态 | ✅ | "今天还没有任务" |

**顶栏布局（今日任务）**：

```
[+ 添加任务] [<] [日历图标 + yy-m-d] [>]
```

- 添加任务按钮在日期控件左侧
- 无独立「今天」按钮（中间日期按钮点击弹出日历，日历内含"今天"选项）
- 日期按钮只有外层边框，无内部实心矩形

**卡片结构**：

```
┌──────────────────────────────────────────┐
│▌ 任务标题          [推进中]  │  便签摘要 │
│▌ 模块 · 负责人               │  第二行   │
└──────────────────────────────────────────┘
  ▲ noteColor 色条   分割线     右侧便签区
```

### 1.2 任务总结

| 功能 | 状态 | 说明 |
|------|------|------|
| 侧边栏入口 | ✅ | 「工作辅助」分组 → 「任务总结」 |
| 路由互斥 | ✅ | 与今日任务/普通看板互斥 |
| 周期选择 | ✅ | 弹窗选择：周/月/季度/年度 |
| 上一/下一周期 | ✅ | 箭头按当前周期单位切换 |
| 当前周期显示 | ✅ | 中间按钮显示范围+offset |
| 回到当前周期 | ✅ | 点击中间按钮 |
| 统计条 | ✅ | 总计/已完成/推进中/规划中/待开始/完成率 |
| 状态分组列表 | ✅ | 已完成→推进中→规划中→待开始→其他 |
| 卡片颜色继承 | ✅ | 与今日任务一致的 noteColor 色条+背景 |
| 点击编辑 | ✅ | 复用 EditTaskView |
| 空状态 | ✅ | "暂无任务" |
| 未知状态兜底 | ✅ | "其他"组 |
| 跨年周期 | ✅ | 完整年份显示 |
| 统计与列表同源 | ✅ | groupedTasks 统一来源 |

**顶栏布局（任务总结）**：

```
[复制汇报文本] [复制表格] [<] [当前周期信息] [>] [周 ▼]
```

- 周期选择为弹出菜单（周/月/季度/年度），使用 `SortModePopover` 样式
- 当前选中周期蓝色高亮
- 日期/周期信息按钮只有外层边框
- 复制按钮在统计条上方

**复制汇报文本格式**：

```
本周工作总结（2026.07.05 - 07.11）
总计：8 项
已完成：3 项
推进中：2 项
规划中：2 项
待开始：1 项
完成率：37%
已完成（3）：
1. 任务名称｜模块｜负责人｜截止 MM.dd
   便签：摘要
...
```

标题随周期变化：
- 周：`本周工作总结`
- 月：`2026年7月工作总结`
- 季度：`2026年第3季度工作总结`
- 年度：`2026年度工作总结`

**复制表格格式**（Tab 分隔）：

```
任务名称	模块	负责人	状态	开始日期	截止日期	便签
...
```

复制内容清理换行/tab，粘贴到 Excel/飞书表格可正确分列。

---

## 2. 数据结构规则

### 2.1 daily_task_placements 表

```sql
CREATE TABLE IF NOT EXISTS daily_task_placements (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,          -- yyyy-MM-dd
    task_id TEXT NOT NULL,       -- 引用 tasks.id
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,             -- 软删除
    UNIQUE(date, task_id)
);
```

### 2.2 核心原则

- **今日任务是引用，不是复制** — placement 只表示"某任务在某天位于今日任务列表"
- 不要复制 title / module / owner / status / note / noteColor 到 placement
- 今日任务卡片必须从原 `tasks` 表读取所有任务内容
- 删除今日任务 = soft delete placement（`deleted_at` 赋值），不删除原任务
- 重新添加时优先恢复 soft-deleted placement（`deleted_at = NULL`）
- 添加逻辑事务化（`BEGIN IMMEDIATE` → findPlacement → restore/insert/duplicate → `COMMIT`）
- 不破坏 `UNIQUE(date, task_id)` 约束
- 今日排序独立 — `daily_task_placements.sort_order` ≠ `tasks.sort_order`

---

## 3. 路由与侧边栏规则

### 3.1 互斥规则

- 今日任务和任务总结是特殊页面，不能与普通看板/模块选中态叠加
- 点击「今日任务」：`showDailyBoard = true, showSummary = false`
- 点击「任务总结」：`showSummary = true, showDailyBoard = false`
- 点击周期/快速查看/模块/回收站等普通入口：必须退出今日任务和任务总结
- 侧边栏选中态同一时间只能有一个

### 3.2 侧边栏分组

```
今日看板
  ├── 今日任务    (list.clipboard)
  └── 任务总结    (doc.text)
```

---

## 4. 任务总结周期规则

### 4.1 周期类型

| 类型 | 枚举值 | 范围 |
|------|--------|------|
| 周 | `week` | 周一 00:00 → 周日 23:59:59 |
| 月 | `month` | 自然月 1日→月末 |
| 季度 | `quarter` | 自然季度 |
| 年度 | `year` | 1/1 → 12/31 |

### 4.2 筛选规则

任务与当前周期有交集才纳入（**不是**"start 或 end 落在周期内"）：

```
task.start <= periodEnd && task.end >= periodStart
```

- start 和 end 都存在：交集判断
- 只有 start：start 落在周期内
- 只有 end：end 落在周期内
- start/end 都没有：暂不纳入
- 排除 deletedAt ≠ nil / 回收站任务

---

## 5. UI 规范

### 5.1 共同规则

- 遵守 flat glass / restrained glass 风格
- 优先复用已有组件：
  - `SeqraTheme` — 颜色/背景/描边
  - `FlatGlassIconButtonStyle` — 图标按钮
  - `FlatGlassTextButtonStyle` — 文字按钮（含 active 高亮）
  - `SidebarButtonStyle` — 侧边栏按钮
  - `SortModePopover` 样式 — 弹出菜单
- 不要临时写新一套按钮或颜色
- 浅色/深色都要检查
- 顶栏按钮与主界面保持一致

### 5.2 卡片规则

- 今日任务和任务总结卡片视觉保持统一
- 左侧竖条：`task.noteColor.signal`
- 卡片背景：3 层 noteColor（glass base + signal tint + background wash）
- 不使用状态色替代任务颜色
- hover 边框：`SeqraTheme.accent.opacity(0.28)`
- 移除按钮：hover 时右上角浮现 `xmark.circle.fill`
- 无拖拽视觉残留（无 opacity/scaleEffect 变化）

### 5.3 按钮规则

- 日期/周期信息按钮：只有外层边框（`SeqraTheme.controlStroke`），无内部实心矩形背景填充
- 功能按钮（添加任务/复制汇报文本/复制表格/周期选择）：可用 `FlatGlassIconButtonStyle` 或 `FlatGlassTextButtonStyle`
- 周期选择弹窗：参考 `SortModePopover` — `sidebarBackground` + `clipShape(RoundedRectangle(16))` + `strokeBorder` + `shadow`

---

## 6. Mac 与 iOS/Server 边界

- 本文件只指导 Mac 端
- iOS 当前是今日任务**只读**展示（`DailyTaskPlacement` 为 Codable struct，非 SwiftData @Model）
- Mac 今日任务是 daily_task_placements 的主写入端
- iOS 写入能力后续另行设计，不要在 Mac 指导文件里要求 iOS 写入
- Server 通过现有 LAN sync API 向 iOS 提供 daily_task_placements
- 不要为 Mac UI 改动同步协议
- 不要把 iOS DailyTaskPlacement 改成 SwiftData @Model（那是独立决策）

---

## 7. 打包规范

```text
1. rm -rf ~/Library/Developer/Xcode/DerivedData/Seqra-*
2. rm -rf /tmp/seqra-dmg-staging
3. 清理 release/ 下旧 .app / .dmg
4. xcodebuild -project Seqra.xcodeproj -scheme Seqra -configuration Release build MARKETING_VERSION=X.Y.Z
5. 找到构建产物 Seqra.app → 重命名为 序格.app
6. 创建 DMG staging：mkdir -p /tmp/seqra-dmg-staging && cp -R 序格.app /tmp/seqra-dmg-staging/ && ln -s /Applications /tmp/seqra-dmg-staging/Applications
7. hdiutil create -volname "序格" -srcfolder /tmp/seqra-dmg-staging -ov -format UDZO /Users/monarch/Documents/工作快速排期/安装包/序格-X.Y.Z-arm64.dmg
8. 清理中间产物：rm -rf /tmp/seqra-dmg-staging && rm -rf 序格.app (build products)
```

**约束**：
- 打包中文名 序格.app（显示名 序格），不打包英文 Seqra.app
- DMG 输出到 `/Users/monarch/Documents/工作快速排期/安装包/`
- 必须全量 build（删除 DerivedData），避免旧 .o 文件
- DMG 内确认是 序格.app，Info.plist 显示名正确
- 打包后清理所有中间产物

---

## 8. 开发禁区

以下操作不要随意执行：

- 不把今日任务改写成独立任务
- 不把任务内容（title/module/note 等）存入 daily_task_placements
- 不用状态色替代任务 card 颜色
- 不改今日任务排序 / 添加 / 移除的事务逻辑
- 不改任务总结筛选规则（交集规则）
- 不把周期选择改回四个铺开的按钮
- 不把复制按钮放回统计条下方
- 不给日期/周期按钮加内部实心矩形
- 不自动改 iOS / server / DB schema
- 不自动 commit

---

## 9. 未来可选迭代（非本轮任务）

| 项目 | 平台 | 状态 |
|------|------|------|
| CSV 文件导出 | Mac | 未开始 |
| Excel 模板导出 | Mac | 未开始 |
| 自定义汇报模板 | Mac | 未开始 |
| 今日任务批量添加 | Mac | 未开始 |
| iOS 今日任务写入 | iOS | 未开始 |
| iOS 任务总结 | iOS | 未开始 |
| daily_task_placements 双向同步 | Mac↔iOS | 未开始 |
| iOS DailyTaskPlacement @Model 迁移 | iOS | 未开始 |
