# Changelog

## 当前开发阶段 / 当前版本

当前阶段：Seqra 1.4.1 macOS + iOS LAN sync / AI 文档重构

### Added

- 新增 AI 专用上下文入口目录 `docs/ai/`。
- 新增 `docs/ai/CURRENT_STATE.md`，用于新 Codex 会话快速了解当前项目状态。
- 新增 `docs/ai/NEXT_ACTIONS.md`，用于记录下一步可直接执行的任务。
- 新增 `docs/ai/DECISIONS.md`，用于记录关键产品和技术决策。
- 新增 `docs/ai/KNOWN_ISSUES.md`，用于记录当前仍有意义的问题和风险。
- 新增 `docs/ai/CONTEXT_INDEX.md`，用于索引当前入口文件和历史归档。
- iOS 设置页新增“同步冲突”入口，显示冲突数量，并提供单条“用电脑版本”或“保留手机”处理动作。
- iOS 通知设置接入系统通知授权、截止日期提醒调度，以及关闭开关时取消已排截止提醒。
- iOS 同步冲突处理页加入电脑端快照保存、字段差异对比，以及单条/批量“用电脑版本”或“保留手机”处理。
- iOS 冲突处理选择“保留手机”后会自动推送本机版本到电脑，成功、失败和仍冲突状态会回写到设置页同步提示。
- iOS 设置页新增同步冲突自动预检：进入设置页会拉取电脑端任务并提前标记本机待推送变更中的冲突。
- iOS 新增本地展示缓存，用于恢复上次拉取/预检后的任务列表，避免杀后台重开后看板/待办空白。
- iOS 任务详情页新增快速推进状态，支持在详情页切换待开始、规划中、推进中和已完成。
- iOS 任务详情页新增便签快速编辑，状态和便签统一通过“应用调整”写入本地待推送。
- iOS 任务卡新增紧凑元信息展示：日期显示为 `yy-M-d`，图标与文字间距收紧，以减少多人参与人时的折叠。
- iOS 列表-详情-状态更新链路完成验收收口：看板/待办任务卡、详情页状态与便签快速应用、返回列表刷新和任务卡信息密度保持一致。
- iOS 动效与交互体验第一轮：看板周期按钮和待办筛选按钮统一为滑块选中态；底栏收起/展开改为当前 tab 图标向右侧圆形按钮收纳/回位；任务卡增加按压反馈，详情页“应用调整”增加成功反馈，列表变化和设置同步按钮增加轻量动效/触感。
- iOS 动效细节继续按减法收口：底栏普通切换只保留选中背景滑动，图标和文字不再跳动；看板周期和待办筛选按钮的选中态从 matched geometry 改为直接位置计算的胶囊滑块；底栏收起减少整体缩放，只保留轻量右移淡出和当前 tab 图标连续性。
- iOS 顶栏/底栏滑块动画继续对齐 macOS 端实现：使用 `.easeOut(duration: 0.16)`，并改为按 `selectedIndex` 驱动滑块动画，减少 enum/object 状态变化带来的不稳定触发。
- iOS 设置二级页面隐藏主底栏：同步冲突、回收站、通知设置、关于我们进入后释放底部空间，返回设置首页后恢复三栏底部导航。
- iOS 关于我们页改为显示真实应用图标、工具能力描述和当前版本号。
- iOS 暗色模式重绘：新增雾灰暗色背景、adaptive surface/text token，并将暗色模式下原蓝色主按钮和滑块同步为 macOS 暗色主题青色。

### Changed

- `handoff.md` 改为当前可接手状态，不再承载完整历史流水账。
- `CHANGELOG.md` 改为只保留当前阶段和最近有用变化。
- 历史交接与变更记录转移到 `docs/archive/`，后续需要追溯时再读取。
- 当前文档明确记录 `ios/Seqra-iOS` 是嵌套独立 Git 仓库，根仓库不跟踪 iOS 源码。
- iOS Xcode target `MARKETING_VERSION` 已从 `1.0` 统一到当前产品版本 `1.4.1`。

### Fixed

- 降低后续 AI / Codex 接手项目时必须加载的默认上下文体量。
- 避免 `handoff.md` 和 `CHANGELOG.md` 继续无限增长。
- 补齐 iOS version conflict 的最小人工出口，避免冲突只表现为推送结果文本。
- 修复 iOS 从电脑拉取后，双端修改同一任务再由手机推送产生冲突时，任务在手机列表中看起来消失的问题；本地 SwiftData 任务现在优先覆盖 pulled cache，push rejected/version_conflict 后会移除对应 pulled cache 条目。
- 修复 iOS 编辑拉取后的任务再推送时显示“没有待推送更新”的问题；编辑保存和详情完成动作现在都会先解析到 SwiftData 持久任务，再标记 `pendingUpdate`。
- 加固 iOS 编辑待推送检测：新增 `PendingUpdateQueue`，保存、创建、恢复和完成任务会记录本地待更新快照，push payload 会合并 SwiftData、本地删除队列和本地更新队列。
- 修复 iOS push 返回版本冲突但设置页“同步冲突”入口为空的问题；rejected 的待更新快照现在会先写回 SwiftData，再标记为 `conflict`。
- 加固 iOS 同步冲突入口：新增 `PendingConflictQueue`，入口合并 SwiftData conflict 与本地冲突快照；rejected 冲突识别不再只依赖 `reason == version_conflict`。
- 修复 iOS 同步冲突差异对比缺电脑端快照时只能提示重新推送的问题；设置页自动预检会回填电脑端快照，冲突选择文案统一为“保留电脑版本 / 保留手机版本”。
- 修复 iOS 先推送触发冲突后差异对比仍可能缺电脑端快照的问题；push 冲突后会尝试重新拉取电脑端任务补齐快照，打开冲突页也会再次补齐。
- 修复 iOS 杀后台再打开后看板/待办为空、进入设置页后才恢复的问题；启动时会恢复本地展示缓存，首次升级缓存为空且已配对时会静默拉取电脑端任务填充首屏。
- 收口 iOS 任务详情页与编辑页分工：详情页用于查看、快速改状态和便签更新，完整字段修改统一进入“编辑完整信息”；底部动作改为“应用调整”。
- 调整 iOS 看板/待办任务卡日期和元信息行密度；该改动只影响 UI 展示，不改变同步、存储或编辑器日期格式。
- 修复 iOS 暗色模式可视性差的问题：设置页、看板、待办、任务详情页、任务编辑页、底栏、分段控件、弹出菜单和任务卡已清理固定浅色材质或低对比暗色文本。
- 验证 iOS 真机删除推送能写入 Mac server/SQLite tombstone：测试任务 `3B1B0EC1-4B03-4664-B0C7-7B2EC98E1838` 删除后写入 `deleted_at=2026-07-01T09:45:11Z`，并产生 iPhone delete sync event。
- iOS 通知设置实装版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 通知设置已通过手机端手动验收。

### Removed

- 根目录 `handoff.md` 与 `CHANGELOG.md` 不再保留完整历史版本流水。
- 未删除历史内容；旧内容已原样归档。

### Notes

- 根仓库当前分支为 `feature/ios-desktop-sync`。
- macOS/package/iOS 当前版本统一为 `1.4.1`。
- iOS 子项目仍是嵌套独立 Git 仓库，后续提交需分别处理根仓库与 `ios/Seqra-iOS`。
- `README.md` 已更新到当前版本和 LAN sync 状态。
- iOS 冲突处理和关于我们优化版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突自动推送闭环版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突可见性修复版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 编辑待推送修复版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 待更新队列加固版本已完成 generic iOS build、签名 generic iPhoneOS build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS rejected 冲突入口显示修复版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS pending conflict 独立兜底队列版本已完成 generic iOS build、iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突自动预检和缺快照回填版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 杀后台启动恢复修复版已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 详情页快速推进版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 冲突差异快照补齐和详情页便签快速编辑版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 任务卡紧凑元信息版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 底栏/顶部滑块动效减法修正版已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 对齐 macOS 滑块动画版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 设置二级页隐藏底栏版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。
- iOS 暗色模式重绘版本已完成 iPhone signed build、`devicectl` 安装和启动，安装到 iPhone `卤鸡爪` 的版本为 `1.4.1`。

## 历史版本

- `docs/archive/handoff-2026-07-01-before-ai-docs-restructure.md`：重构前完整交接文档。
- `docs/archive/changelog-2026-07-01-before-ai-docs-restructure.md`：重构前完整变更日志。
