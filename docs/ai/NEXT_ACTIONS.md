# Next Actions

## 当前任务

继续推进 Seqra 1.4.1 macOS + iOS LAN sync 收尾，并验证 Android 原生端真实同步闭环。

## 目标

让后续 Codex 可以在少量文件内明确当前项目状态，并能直接执行 Android 真机 LAN sync 联调、iOS/macOS 同步验收等下一批任务。

## 执行顺序

1. 同时检查根仓库和 iOS 子仓库状态：`git status --short --branch` 与 `git -C ios/Seqra-iOS status --short --branch`。
2. 用可访问 Mac LAN IP 的 Android 设备或模拟器安装 `安装包/Seqra-1.4.1-android-debug.apk`。
3. 按 `docs/android-lan-sync-test.md` 验证 Android 真实同步闭环：手动输入 IP/端口保存电脑地址、测试连接、拉取任务后看板/待办刷新、进入任务详情页编辑状态/便签、重启后确认缓存显示、回到列表确认刷新、再从设置页推送到电脑。
4. 决定并记录 `ios/Seqra-iOS` 的 Git 归属策略：独立仓库、submodule，或合并进根仓库。
5. 补充界面层验收：Mac 自动刷新、回收站显示、iOS 再拉取后任务不复活。
6. Android 下一阶段补扫码/自动发现配对、冲突详情、回收站详情和 flatglass/liquid 视觉 polish；Room 可在真实同步流程稳定后接入。当前 Android 只支持手动输入 IP / 端口配对。
7. 若删除同步后续仍异常，优先检查 iOS tombstone upload、pending delete queue、server `sync_events` 和 Mac SQLite `deleted_at`。
8. 在已安装到 iPhone `卤鸡爪` 的版本里复测编辑待推送：先从电脑拉取任务，在手机编辑同一任务并保存，确认保存提示出现“待推送 X 项”，设置页推送不再显示“没有待推送更新”。
9. 复测冲突路径：电脑端也修改同一任务后，先进入手机设置页，确认不点击推送也能自动预检并显示“同步冲突”条数；进入冲突页后确认差异对比不再提示缺电脑端快照。若先点推送触发冲突，也应在 push 后或打开冲突页时自动补齐电脑端快照。
10. 手机端体验 iOS 暗色模式重绘版和动效减法版，继续按真实体验问题做最小修正。
11. 后续版本升级时同步更新 `README.md`、handoff、changelog 和 AI 接手文档。

## 验收标准

- 根仓库和 iOS 子仓库状态均被明确检查，不再只看根仓库。
- Android 必须保持原生 Kotlin + Jetpack Compose 实现，不从 Swift 自动转换。
- Android 产品壳子应保持三栏结构：看板、待办、设置，不增加日历/统计等额外主 tab。
- Android 功能验收以真实 LAN sync 为准：手动地址保存、健康检查、拉取后看板/待办刷新、任务详情页本地编辑、推送和错误状态都能在 Android 端完成。
- iOS Git 归属策略被写入 `docs/ai/DECISIONS.md` 或明确标为待确认。
- iOS 版本号已跟随 macOS/package 统一到 `1.4.1`，后续变更需同时更新三端版本记录。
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

## 注意事项

- 不要把 `docs/archive/` 当作默认上下文；只有追溯历史时再读。
- 不要只运行根仓库 `git status`，因为 `ios/Seqra-iOS` 是嵌套独立 Git 仓库。
- 不要在 iOS 正常 push 中覆盖桌面 `note_color` / `sort_order`。
- 不要把 planner date 字段改回 ISO timestamp；`start_date` / `due_date` 必须保持 `yyyy-MM-dd`。
- 不要把 iOS 任务卡的 `yy-M-d` 展示格式误用到 API、编辑器或存储层。
- 不要把本机 `server/data` 打进 macOS 交付包。
- 不要顺手重构无关业务代码；当前阶段围绕 iOS/macOS 同步收尾小步推进。
- 不要为 Android 引入云同步、账号体系或 Web 端；优先兼容现有 Mac LAN server。
