# iOS 2.0 UI 实施基线（从 mac 2.0 提炼）

本文件是 iOS Seqra 2.0 UI 复刻的唯一实施依据，提炼自 mac 2.0 源码（`native-mac/Seqra/`）。产品语义 100% 对齐 mac 2.0；形态按 iOS 映射：侧栏→底部 Tab，Context Panel→全屏任务详情，右键菜单→长按菜单/滑动操作，hover 态→无。

## 1. 主题系统（v2-14 三元模型）

不再是浅/暗二元。**accent + background + foreground(表面)** 三个 hex 派生全部界面色。参考实现：`native-mac/Seqra/ThemeManager.swift:85-232`。

### 6 个预设

| 预设 | accent | background | foreground |
|---|---|---|---|
| 序格紫（默认） | #7C6CF0 | #F6F7FB | #FFFFFF |
| 暗夜蓝 | #339CFF | #181A1F | #23262D |
| 米纸 | #C96F2B | #F5F1E8 | #FFFDF8 |
| 墨绿 | #2FA46F | #101816 | #1B2422 |
| 樱粉 | #E15A9B | #FBF3F6 | #FFFFFF |
| 石墨 | #8E96A8 | #F2F3F5 | #FFFFFF |

### 派生规则（严格执行）

- accentDeep = accent 压暗 10%；accentSoft = accent 12% 不透明度
- textPrimary = 亮表面 #20242F / 暗表面 #F2F3F7
- textSecondary = textPrimary 62% 不透明度；textTertiary = 38%
- divider = 表面向墨色混合 13%；cardBorder = 9%；progressTrack = 6%
- fieldBackground = 4.5%；fieldStroke = 16%；controlFill = 6%；controlStroke = 14%
- heroGradient = accent 提亮 28% → 压暗 12%（135°）
- 全局 `.tint(accent)`

### 固定语义色（不随主题变）

| token | hex | 用途 |
|---|---|---|
| success | #34C08B | 完成/进行中绿、低优先级 |
| warning | #F5A623 | 中优先级/推进中/预警 |
| danger | #F2635B | 高优先级/逾期/删除 |
| info | #4C8DFF | 规划中蓝 |

- 优先级：高=danger、中=warning、低=success
- 状态：待开始=textSecondary 灰、规划中=info、推进中=warning、已完成=success
- 分支列头循环色：#F7B733 / #8A63F6 / #4C8DFF / #34C08B
- 标签色板（同色 14% 底 + 深文字）：蓝 #3D7BFA、绿 #2FA46F、紫 #7A5AF8、青 #1FA9A0、橙 #E8842B、粉 #E15A9B、黄 #C99A18、灰 #6B7288
- Space 预设 8 色：#7C6CF0 / #4C8DFF / #34C08B / #F5A623 / #F2635B / #E15A9B / #1FA9A0 / #6B7288
- 画布连接曲线灰 #D8DAE6

## 2. 字体（系统栈 PingFang SC / SF Pro，中文禁斜体）

| 用途 | 字号/字重 |
|---|---|
| 页头/弹窗标题 | 17 semibold |
| 今日页大标题 | 20 bold |
| 导航项/卡片标题 | 13（选中 semibold） |
| 区块标题 | 13 semibold |
| 正文/任务行 | 12 regular/medium |
| 辅助说明 | 11 secondary/tertiary |
| 统计大数字 | 26 bold + monospacedDigit |
| 标签胶囊 | 10–11 medium |
| 所有数字 | .monospacedDigit() |

## 3. 圆角 / 间距 / 尺寸

- radiusCard 12 ｜ radiusControl 8 ｜ radiusChip 5 ｜ radiusPill 8
- 间距刻度：4 / 8 / 12 / 16 / 20 / 24
- **默认无阴影**，仅 1px cardBorder 分隔；浮层用 black 8% blur 12
- 任务行高 min 38；主按钮高 28（弹窗 footer 34，详情操作行 32）
- 输入框/菜单字段高 34，水平 padding 10，fieldBackground + fieldStroke 1px，radius 8
- 进度条高 5（详情行 4），轨道 progressTrack，填充 accent
- checkbox 16（今日重点大卡 22），描边 1.5；未完成 = 优先级色圆环，完成 = accent 实底白勾
- 甘特：任务列 200 / 行高 30 / 表头 38 / bar 高 18 圆角 4

## 4. 组件风格

- PrimaryButtonStyle：accent 实底白字 12 medium、radius 8、pressed 0.82、disabled 0.45
- SecondaryButtonStyle：cardBackground 底 + cardBorder 1px + textPrimary
- DangerButtonStyle：白底 danger 红字 + danger 65% 描边
- TagChip：11 medium、padding 6/2、radius 5、14% 浅底 + 同色深文字
- StatCard：12 圆角卡、label 11 / 大数字 26 bold / 趋势小字 + 迷你柱图（柱宽 8、radius 2、0.55 不透明度 pastel）
- EmptyStateView：28 light 图标 + 11 tertiary 文字居中，上下 padding 40
- 动效：selection 0.16s / press 0.10s / popover 0.18s easeOut
- 所有 ScrollView 隐藏滚动指示器
- 品牌气质：简洁、轻快、可靠；反渐变玻璃、扫读优先、原生可信

## 5. 页面规格摘要（详见 mac 源码与 docs/ios-2.0-development-audit-design.md）

### 今日页
- 标题"今日重点 🔥" 20 bold + 右侧"{M月d日} · 周X · 农历{X月X日}" 12 secondary（Chinese calendar 自算）
- 有进行中重点时显示绿色"进行中"胶囊
- 日期导航：< > 圆环按钮 26 + 日期文本 + 非今天时"回到今天"
- 重点大卡：左栏 checkbox 22（优先级色圆环）+ 标题 15 semibold 两行 + Space chip + 备注 12 三行；右栏固定 150 宽竖排（状态胶囊、优先级色点+文字、起止日期、子任务 n/m + 80×4 进度条、逾期红字"已逾期 n 天"）
- 今日任务：起止覆盖查看日、按优先级排序、**排除重点任务**、已完成折叠"已完成 n ▾"
- 本周推进 4 统计卡（110 高）：本周完成率（趋势+紫柱图）/ 完成任务 n/m（橙柱图）/ 今日完成（绿柱图）/ 连续专注或本周逾期
- 重点无数量上限（iOS 旧版硬上限 3 需取消）

### 任务页
- 分组固定顺序：规划中 → 推进中 → 待开始 → 已完成（默认折叠）
- 组标题 = 状态名 13 semibold + 计数；组内优先级高→低，同级按截止日期
- 排除子任务与已删；空态 EmptyStateView

### 周期页（甘特）
- 三档 segmented 周/月/季度 + 状态筛选 segmented（全部/未完成/已完成）+ 范围导航（< > + "回到本期"）+ 4 统计卡
- 甘特：左任务列 200 + 时间轴（周=7 天列；月=4–6 周格；季=13 周格）；bar 按状态四色，足够宽内嵌白 10 号标题；今日列 accentSoft 高亮
- 周期纯自然派生（锚定日期+周/月/季），任务与范围任意重叠即展示；新建/编辑无周期字段
- iOS 小屏适配：周视图全量甘特；月/季可降级为压缩迷你甘特或热力日历

### 空间页
- 总览：大卡片网格（icon 块 36 radius 8 + 名称 + 描述 + 进度条 + "n 进行中 / n 已完成 · x%"）
- 详情：面包屑"空间 / {名}" + 画布/列表切换（默认画布）
- 画布：顶部居中 Space 根卡（宽 300）→ 灰 Bezier 曲线（#D8DAE6 1.5px + 列顶 6px 圆点）→ 分支列横排（列宽 240 距 16；列头卡 3px 色条 + 序号 01 + 名 + n/m + …菜单；整列 6% 浅底；任务小卡标题 12 medium 两行 + 优先级 chip + 状态彩色 10 号 + 日期；列底"＋ 添加任务"虚框；列尾"+ 添加分支"虚框列；有未选分支任务时最右"未分配分支"灰列）
- iOS 小屏适配：可纵向堆叠分支列替代横滚；列表视图保底
- 列表：Space → 分支 → 任务三层树 + 未分配分支区 + 暂不分类区

### 数据页
- 范围 segmented 本周/本月/本季度（与周期页同一 cycleMode 派生源）+ 范围导航
- 4 统计卡：任务总数/已完成/完成率/逾期
- 状态分布横向堆叠条（完成绿/进行蓝/规划灰/逾期红）+ 图例
- Space 进度列表（彩点+名+进度条+n/m）
- 周期汇报生成：纯文本卡片 + "复制"按钮 + accent toast"已复制到剪贴板"
- 统计过滤子任务与已删

### 回收站
- 说明行"任务将在 15 天后自动彻底删除" + "清空回收站"（danger 次按钮）
- 行 = 标题 + "删除于 M月d日 · Space名" + "恢复" + "彻底删除"红字
- 两操作均确认 alert；保留期 15 天（对齐 `PlannerStore.trashRetentionDays`）

### 任务详情（Context Panel 映射为全屏页）
- 顶行"任务详情" + ⚡今日重点开关
- 标题区：Space chip → 标题 17 semibold → 进度行（有子任务=进度条+n/m·x%，无=状态点+状态字）
- 元信息卡：📅 日期/👤 负责人/🏷 优先级/⌂ 空间/⑂ 分支（无归属"暂不分类"）
- 备注卡（有才显示）；子任务卡（n/m + 进度条 + checkbox 行 + 底部"添加子任务"内联输入）
- 底部"编辑任务"(Primary) 与"移到回收站"(Danger) 50/50 同高 32

### 新建/编辑表单
- 字段：标题、备注（多行）、空间（含"暂不关联"+ 菜单底部"新建空间…"行内输入回车创建）、分支（随空间联动，未选空间禁用，"暂不分配"）、状态、优先级、负责人、开始日期、截止日期（截止≥开始实时钳制）
- 默认值：状态待开始、优先级中、开始今天、截止今天+3 天
- 字段 chrome：高 34、fieldBackground + fieldStroke 1px、radius 8；菜单字段与输入框同 chrome
- 无周期字段、无模块字段

## 6. Tab 结构（iOS 映射）

5 Tab：今日(sun.max) / 周期(calendar) / 任务(checklist) / 空间(square.grid.2x2) / 我的(person.circle)
- "我的"页聚合：数据、回收站、设置三个二级入口
- 沿用 LiquidFlatTabBar 资产，视觉换 token

## 7. 数据层硬规则（所有阶段遵守）

- 新增/修改写入必须显式处理 `TaskDomainError`，禁止 `try? save()`；用 `TaskDataStore.saveAndVerify`
- 只通过 `SyncService` 推拉，不另建网络路径
- 不新增周期手工选择 UI；cycleID 按日期派生
- Step 只在详情页显示，主列表不平铺
- 不重新引入任务扁平 `module`
