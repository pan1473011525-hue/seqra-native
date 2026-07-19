# iOS 2.0 交接文档（Kimi → Codex）

> 交接时间：2026-07-19 ｜ 交接方：Kimi（iOS 端 UI / 前端负责人）
> 接收方：Codex（非前端问题：同步 / 服务端 / 数据层）

---

## ⛔ UI 冻结声明（最高优先级）

**iOS 端 UI 自 2026-07-19 起冻结。** 所有页面布局、字号、间距、配色、组件样式、
交互手势均已与产品 owner 逐屏验收定稿。没有 owner 的明确指令，**不要修改任何
SwiftUI 视图代码**，包括但不限于：

- 任何 `*Screen.swift` / 视图结构体 / ButtonStyle / 主题 token；
- `SeqraIOSTheme.swift` 的 Mobile 刻度与主题计算属性；
- 页面头部、导航组件、卡片样式、按钮尺寸的"顺手优化"。

修非前端 bug 时如需触碰视图文件，只允许改动**数据流 / 回调 / 状态逻辑**，
不允许调整任何视觉呈现。拿不准的先问 owner。

---

## 一、当前状态（已全部真机验证）

| 模块 | 状态 |
| --- | --- |
| 数据层（Space→Branch→Task、cycle_id、同步 v3 载荷、冲突感知合并） | ✅ 完成（Codex 交付，Kimi 已验收） |
| 全页面复刻 mac 2.0 产品形态（今日/周期/任务/空间/我的） | ✅ 完成 |
| 移动原生改造（触控 44、Mobile 刻度、手势、滑动操作） | ✅ 完成 |
| mac 三元主题系统实装（6 预设 + 自定义三槽，整 App 换肤） | ✅ 完成 |
| 五个主 tab 页头统一（20 semibold、顶 12、题下 16、区块 24） | ✅ 完成 |
| 周期导航组件统一（按钮固定两端、文本居中、本期强调色、点文本回本期） | ✅ 完成 |
| 死代码清理（旧 SettingsScreen 及配套组件，约 450 行） | ✅ 完成 |
| 编译门槛：0 error / 0 Swift warning | ✅ 每次交付前必过 |

## 二、代码地图（`ios/Seqra-iOS/Seqra-iOS/`）

> 注意：`ios/` 目录被 `.gitignore` 忽略，源码不进 git，改动只存在于工作区。

| 文件 | 职责 |
| --- | --- |
| `ContentView.swift` | 根视图 / Tab 容器 / 任务页(TodoScreen) / 回收站 / 同步冲突 / 通知设置 / 关于 / 任务编辑器 / 共享按钮样式与卡片构件 |
| `TodayScreen.swift` | 今日重点页（日期导航、重点大卡、今日任务、本周统计） |
| `CycleScreen.swift` | 周期页（segmented、统计卡、甘特图） |
| `DataScreen.swift` | 数据页（统计、状态分布、空间进度、周期汇报生成） |
| `SpaceScreen.swift` | 空间页（总览网格 / 详情 / 画布 / 列表 / 排序菜单） |
| `MineScreen.swift` | 我的页（同步、数据、主题、通用四分组大卡片） |
| `CycleRangeNavigator.swift` | 周期/数据页共享范围导航（`<` 左端 `>` 右端、文本居中、本期强调色、点文本回本期） |
| `SeqraIOSTheme.swift` | 全部主题 token 与 Mobile 刻度；静态属性读 IOSThemeManager palette |
| `Models/` | TaskItem / SpaceItem / SpaceModuleItem（SwiftData，模型备份 v4） |
| `Network/` | SyncService / PairingService（同步 v3 语义，含 cycle_id） |
| `Notifications/` | 本地提醒调度 |
| `Scanner/` | 扫码配对 |

## 三、关键 UI 约定（改了就会被回滚）

1. **颜色一律走 `SeqraIOSTheme.*` 静态计算属性**（读主题 manager palette），禁止硬编码色值；
   根视图 `.id(theme.revision)` 整树重建换主题。
2. **字号/尺寸一律走 `SeqraIOSTheme.Mobile.*` 刻度**，禁止裸写数字。
3. 页头标准：顶部 padding 12 + `fontTitle`(20 semibold) + 标题距内容 16 + 区块间距 24。
4. 卡片标准：`cardBackground` 实底 + 1px `cardBorder` + radius 12 + padding 16，**框内无分割线**。
5. 图标方块标准：40×40 圆角 10，底色 = 语义色 12% 浅底，图标 = 语义色。
6. 按钮三档：`PrimaryButtonStyle`(高 50) / `SecondaryButtonStyle`(高 44) /
   `CompactPrimaryButtonStyle` / `CompactSecondaryButtonStyle`（高 32，页头/区块标题行内 CTA 专用）。
7. 周期/日期导航：切换钮固定两端，文本居中；当前所处日期/周期 = 强调色；
   **点击中间文本回到当前**，不再使用"回到今天/本周"文字按钮。

## 四、分工边界与待修问题（Codex 侧）

以下问题 **owner 已明确归 Codex 修**，与 UI 无关，修的时候不要碰视图层：

1. **配对成功但拉取失败**：iOS 扫码配对成功，但拉取任务时服务端返回 500。
   方向：服务端 `/sync` 路由在 v5 schema + v3 载荷下的异常，查服务端日志与
   `server/src/routes/sync.js`。
2. **双端数据不一致**：iOS 拉取到的是"1.x 数据导入适配版"，而不是 mac 端当前真实数据
   （owner 在 mac 新建了 2 个空间项目并移动了任务，iOS 拉不到）。方向：服务端 SQLite
   数据源 / mac 端写库路径 / 同步路由读取口径，需要 mac 端协同排查时一起改。
3. **滑动时排序抖动**（回归验证项）：任务卡片/甘特图在上下滑动时顺序变化。
   Kimi 已在视图层补了全序 tiebreaker（今日页 F2：sortOrder→taskId；任务页：
   priority→dueDate→title→createdAt→id），请真机回归；若仍复现，查数据层是否在
   每次拉取/合并时重排了存储顺序——**不要改视图排序逻辑来"修"**。

## 五、构建与真机装机

```bash
# 模拟器验证（门槛：0 error / 0 Swift warning）
xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS \
  -sdk iphonesimulator -configuration Debug \
  -derivedDataPath /private/tmp/seqra-ios-dd build CODE_SIGNING_ALLOWED=NO

# 真机构建 + 安装 + 启动（iPhone 17 Pro Max，团队 PZLFFYYDKW）
xcodebuild -project ios/Seqra-iOS/Seqra-iOS.xcodeproj -scheme Seqra-iOS \
  -destination 'id=28D36254-E2F2-59E9-AED1-30942B44C034' -configuration Debug \
  -derivedDataPath /private/tmp/seqra-ios-device-dd build -allowProvisioningUpdates
xcrun devicectl device install app --device 28D36254-E2F2-59E9-AED1-30942B44C034 \
  /private/tmp/seqra-ios-device-dd/Build/Products/Debug-iphoneos/Seqra-iOS.app
xcrun devicectl device process launch --device 28D36254-E2F2-59E9-AED1-30942B44C034 com.local.Seqra-iOS
```

## 六、相关文档

- `docs/ios-2.0-foundation-handoff.md`：数据层/同步层交接（Codex → Kimi，已验收）
- `docs/ios-2.0-foundation-acceptance.md`：底层验收记录
- `docs/ios-2.0-ui-spec.md` / `docs/ios-2.0-mobile-adaptation.md`：UI 规格与移动改造基线
- `docs/mac-2.0-ui-freeze-handoff.md`：mac 端交接（同批次）
