# macOS 今日重点拖动排序反馈

日期：2026-10-16。分支：`codex/mac-focus-drag-feedback`。

## 改动

- 按实际卡片宽度判断左右半区，分别表示插到该任务之前、之后，符合双列网格的阅读顺序。
- 源卡淡化并保留虚线占位；目标卡显示轮廓、有效放置区域内的插入线，以及“松手移到第 N 位”。
- 使用紧凑拖影，避免遮挡目标提示。成功保存后显示位置确认并短暂高亮移动后的卡片；保存失败显示错误提示。
- 拖动 provider 释放、Escape、页面离开、日期切换均可清理会话。每次会话使用独立 token，防止旧拖动的迟到回调清空新拖动。没有轮询鼠标硬件状态。
- 只接受本页发起的重点排序；沿用原有 `PlannerStore.reorderTodayFocus`，没有修改数据库结构、任务全局排序或同步协议。

## 验证结果与边界

- Debug app 构建成功。
- `verify-mac-tests.sh -only-testing:SeqraTests/CrossPageFocusTests -only-testing:SeqraTests/DailyFocusRepositoryValidation`：8 项通过，0 失败。
- 覆盖动态卡宽、左右落点、跨行首尾、相邻不变、无效任务、provider 存活/释放、旧 provider 延迟释放、SQLite 持久化、另一日期及任务全局顺序保持。
- 独立测试应用中检查了源卡占位、Escape 后恢复、卡片详情与完成按钮，以及切换日期清除拖动反馈。
- 使用临时源码副本注入拖动状态，检查了目标轮廓、插入线和“松手移到第 2 位”的实际渲染。该检查证明布局和文案可见，不等同于完成真实拖放。
- CUA 原生拖动能触发 begin/enter，但未能稳定完成 move/up/performDrop，期间后续鼠标操作会排队，Escape 可退出。因此完整松手排序、窗外松手及拖动自动滚动仍需手动验收，未宣称已通过。
- 最初沙箱构建因 Xcode macro 服务权限失败；正常构建环境复验通过。临时诊断日志和预览注入只在 `/tmp/seqra-focus-drag-ui/source`，没有进入生产源码。

## 证据

- `xctest.log`：最终测试输出及自动清理结果。
- `xcodebuild-tests.log`：8 项测试的完整构建与执行记录。
- `build-ui.log`：最终 UI 预览构建记录。
- `native-drag-diagnostics.log`：隔离应用的拖动诊断记录，含已移除轮询方案的失败证据。
- 完整结果包保留在 `/tmp/seqra-mac-tests.c8vM71/SeqraTests.xcresult`。

## 清理与交付状态

- 本次 3 个测试目录、1 个重复使用的 UI 验证目录，共 24 个不同的 Build/编译缓存目录已核对不存在。
- UI 验证共启动 4 轮，每轮退出后均注销并清理临时 `Seqra.app`；没有遗留本次测试应用。
- 保留源码副本、日志、测试数据、DerivedData/Logs 和 `.xcresult`，没有删除整个证据目录。
- 只清理本次登记的临时路径；没有挂载 DMG，也没有清理历史安装包或真实用户数据。
- 代码位于独立 macOS 工作区；本次没有生成新 DMG、替换已安装应用或合并回主线。
