# Next Actions

> 2026-08-31 / Seqra 2.4.0：当前唯一优先事项是完成 Release 构建、DMG/IPA 结构与版本校验、校验和及实现报告。2.4.0 后再独立处理 Apple Developer ID/公证、可安装 iOS 签名、数据库静态加密与 iPad 专项适配；这些不属于本轮选定范围。普通拉取不得丢失本地队列，危险覆盖前必须完成恢复快照，LAN 写接口必须保持 HTTPS + 证书固定 + 签名 + nonce。下方 1.x 任务清单仅保留为历史上下文。

## 当前任务

iOS 任务总结只读阶段已完成（`feature/ios-summary-entry`），等待合并 main。

## 近期可选方向

### 安装包回归测试
- 使用 `安装包/序格-1.5.1-arm64.dmg` 做实际安装/覆盖安装回归。
- 重点验证主界面、左侧「工作辅助」入口、今日任务、任务总结、顶栏按钮、日期/周期控件、复制操作、浅色/深色模式。

### Mac 任务总结后续
- CSV 文件导出（UTF-8 BOM 兼容 Excel）
- Excel 模板导出
- 自定义汇报模板暂不优先，建议先做 CSV 或 Excel 导出之一

### iOS 今日任务写入能力
- 暂缓。
- iOS 端添加任务到今日
- iOS 端从今日移除
- iOS → Mac daily_task_placements 双向同步
- **重要**：iOS DailyTaskPlacement 当前为 Codable struct（JSON 文件缓存），写入前需先确定是否迁移为 SwiftData @Model 或继续使用 JSON 文件读写方案

### Android
- 继续 LAN sync 真机联调验收

## 已完成

- **daily-board-and-summary-mvp 已合并 main**：merge commit `05441ce1`，tag `daily-board-and-summary-mvp-merged`
- **Mac 今日任务看板**：数据层、入口、添加/移除/重添加、拖拽排序、卡片编辑、便签、颜色继承、稳定性补丁
- **Mac 任务总结 MVP**：入口、周/月/季度/年度周期选择弹窗、统计、分组列表、复制汇报文本/表格、边界 polish
- **Mac UI 收口**：今日任务/任务总结顶栏按钮、日期/周期控件、左侧工作辅助入口已按主界面 flatglass 按钮与日历控件规范对齐
- **iOS 今日任务只读**：展示、日期切换、详情、空状态
- **iOS 任务总结只读**：周期切换、本地统计、状态分组、复制汇报文本、复制表格
- **iOS 同步**：配对/拉取/推送/冲突处理多轮加固
- **Android**：项目骨架、LAN sync 基础、详情编辑

## 注意事项

- iOS DailyTaskPlacement 保持 Codable struct，不要改回 @Model
- 后续 iOS 写入须先解决存储方案
- `feature/daily-board-and-summary` 已合并 Mac Phase 1-6 全部工作，tag `daily-board-and-summary-mvp-merged`
- 当前主线 `main` clean，HEAD `05441ce1`
- 版本号：macOS `1.5.1`，iOS `1.4.1`，Android `1.4.1`

## 验收标准

（保留原有 Android/iOS 验收标准，此处省略重复内容）
- iOS 删除同步链路已有真机服务端/SQLite 验收结果，界面层验收单独记录成功或失败点。
- iOS 冲突 rejected 后，本地任务应继续可见，不能被上一次 pull 的缓存覆盖或遮蔽。
- iOS 设置页应自动预检本机待推送任务与电脑端当前任务的版本/内容差异；已有冲突缺电脑端快照时应自动补齐对比数据。
- iOS 离线修改应先可靠进入本地待推送队列；电脑端快照只用于冲突对比，离线时缺快照不应阻塞之后联网推送或补齐差异。
- iOS 杀后台再打开后，看板/待办应直接显示上次拉取/预检后的任务展示缓存，不应依赖进入设置页触发远端拉取。
- iOS 任务详情页应保持“查看 + 快速动作”，可快速改状态和便签；编辑页承担完整字段修改，不要把完整表单重复塞进详情页。
- iOS 任务卡可用 `yy-M-d` 短日期展示以节省手机端空间；这只是 UI 展示层格式，不代表同步或存储格式。
- iOS 列表-详情-状态更新链路当前已验收一致，不要为了“收口”新加待办页显示规则。
- iOS 动效优化应保持原生工具感：150-250ms 左右的状态反馈为主，避免夸张弹跳、装饰性动画和过度 matched geometry。
- iOS 底栏普通点击切换时不要再给图标和文字加缩放/跳动动画；常态切换只保留选中背景滑动，收起/展开时才使用当前 tab 图标共享元素。
- iOS 顶栏/底栏滑块动画参考 macOS `native-mac/Seqra/SeqraMotion.swift` 和 `SlidingSelectionBackground`：正常曲线是 `.easeOut(duration: 0.16)`，滑块动画 value 应优先绑定 `selectedIndex`。
- iOS 设置里的二级页面应隐藏主底栏；回收站、同步冲突、通知设置、关于我们只保留导航返回层级，返回设置首页再恢复底栏。
- iOS 暗色模式应使用雾灰暗色背景提升可视性，主强调按钮/滑块在暗色模式下使用 macOS 暗色主题青色；不要回退到纯黑大底或固定浅色材质块。
- iOS 编辑保存后必须让 SwiftData 持久任务进入 `pendingUpdate`；即使编辑入口来自 pulled cache，也不能只改内存缓存对象。
- 任何修改都不破坏 macOS 本地 SQLite 数据和 `server/data` 排除打包策略。
- AI 接手文档保持短小，不把新流水账继续塞回根目录 `handoff.md`。
- 当前优先做实际安装包回归测试；如进入新增能力，优先评估 CSV 或 Excel 导出。iOS 今日任务写入能力暂缓。

## 注意事项

- 不要把 `docs/archive/` 当作默认上下文；只有追溯历史时再读。
- 不要只运行根仓库 `git status`，因为 `ios/Seqra-iOS` 是嵌套独立 Git 仓库。
- 不要在 iOS 正常 push 中覆盖桌面 `note_color` / `sort_order`。
- 不要把 planner date 字段改回 ISO timestamp；`start_date` / `due_date` 必须保持 `yyyy-MM-dd`。
- 不要把 iOS 任务卡的 `yy-M-d` 展示格式误用到 API、编辑器或存储层。
- 不要把本机 `server/data` 打进 macOS 交付包。
- 不要顺手重构无关业务代码；当前阶段围绕 Android 真机 LAN 端到端验收小步推进。
- 不要为 Android 引入云同步、账号体系或 Web 端；优先兼容现有 Mac LAN server。
- 不要在本阶段补扫码/自动发现配对、冲突详情、回收站详情或视觉精修；这些留到真机验收稳定之后。
