# 小任务卡翻转修复记录

日期：2026-10-13。分支：`codex/mac-small-card-flip`，从 `main` 的 `3222545559a901b54b31a6fae782248cf0768333` 创建。本次只修任务详情翻出/翻回；不合并、不打包、不发布，不改已交付 2.8.1 / 2.8.2 安装包。

## 改动

`GlassWorkspace.swift` 原先将收起容器限制为至少 180×120 点，翻转前脸又固定使用 216 点高的重点卡。小卡虽然返回正确中心，最后仍比来源大，移除覆盖层时产生尺寸跳变。

现在锚点携带来源卡片的视图，只挂载被选中的前脸，按实际来源尺寸及祖先缩放绘制。取消收起尺寸下限，详情背面保持最终阅读尺寸，通过缩放参与动画，避免开合过程中反复挤压文本布局。关闭等待动画移除后清理覆盖层。来源前脸禁用输入、隐藏辅助功能；既有打开/关闭动作、动画时长、大卡尺寸和减弱动态效果路径保留。

原 E5 策略仍保留：打开时解析一次来源位置，在本次展示期间冻结；任务内容变化时更新前脸，关闭清理选中状态。两个现有测试脚本仅适配锚点值类型，保留原断言。

## 同一数据集对比

新入口：`bash scripts/verify-mac-card-flip.sh`。临时编译真实 `SpacePage`、`TaskRow`、`GlassFocusCard` 和生产翻转实现；不向产品 target 加测试代码。固定 5 条任务、2 张画布卡，窗口 1248×800，主题 seqraPurple。6 个有来源的场景通过原生 NSEvent 点击打开；fallback 和关闭通过现有状态动作触发。

- 数据 SHA256：`84661d6b962f65bc1a9ae9eb0b50ca87523d90024a27a381284088397d9f2401`。
- 前后及减弱动态效果三次使用相同测试源码，SHA256：`25d410f2e820a4a80775a1bc0bff3eb3324f4c7e387cfb57e716b2231f420c5a`。
- 每次使用独立 `com.seqra.audit.*` bundle ID、临时 home / `SEQRA_DATA_DIR`，串行运行；未操作用户真实任务与偏好。

下表取覆盖层移除前最后一次**完成布局**的容器尺寸，单位为点；测量精度显示到三位小数。

| 场景 | 实际来源 | main 修复前 | 本分支修复后 |
| --- | --- | --- | --- |
| 100% 短标题画布卡 | 224×57 | 224.013×120.007 | 224.042×57.029 |
| 100% 换行标题画布卡 | 224×69 | 224.066×120.037 | 224.044×69.030 |
| 50% 短标题画布卡 | 112×38 | 180.006×120.003 | 112.002×38.001 |
| 50% 换行标题画布卡 | 112×38 | 180.038×120.020 | 112.054×38.032 |
| 任务列表行 | 860×44 | 860×120 | 859.998×44.004 |
| 大重点卡 | 480×216 | 480×216 | 480.076×216.058 |
| 缺少来源 fallback | 480×216 | 480.106×216.081 | 480.060×216.046 |

7 个场景收回末次容器布局的坐标/尺寸最大误差：修复前 **82.019760 点**，修复后 **0.075760 点**；原 1 点验收阈值没有放宽。翻转前脸的独立局部尺寸和 SwiftUI 坐标在开合端点均与来源一致，误差为 0 点。

背面 NSView 在一次开合中观测到的不同 bounds 尺寸，从每例 **147–182 种变为 1 种（720×400）**。这是尺寸变化数量，不是布局调用次数或 FPS。前后版本 7/7 初始截图字节一致；修复后普通与减弱动态效果各 7/7 开卡前/关卡后截图字节一致。已查看真实画布恢复截图；静态截图不能证明逐帧视觉连续。

## 实际验证结果

| 命令 | 退出码 / 实际输出关键行 | 验证范围 |
| --- | --- | --- |
| `bash scripts/verify-mac-card-flip.sh --baseline 3222545` | 1（预期）；100% 24 项、50% 16 项几何断言失败 | 反证：原实现真实失败；点击、居中稳定、清理、大卡及 fallback 通过 |
| `bash scripts/verify-mac-card-flip.sh` | 0；两次 `SEQRA_CARD_FLIP_AUDIT_PASSED`，`SEQRA_CARD_FLIP_VERIFIED` | 7 个普通动画场景，0 失败 |
| `bash scripts/verify-mac-card-flip.sh --reduced` | 0；两次 `SEQRA_CARD_FLIP_AUDIT_PASSED`，`SEQRA_CARD_FLIP_VERIFIED` | 7 个场景，0 失败；无翻转前脸挂载，覆盖层均清理 |
| `bash scripts/verify-mac-space-performance.sh --virtualized` | 0；`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | 既有 600 任务场景；初始 mounted=96、measured=600；pan30 bodies=0、metrics=0、queries=0、worldReads=0；布局冻结漂移=0 |
| `bash scripts/verify-mac-frame-capture.sh` | 重试 0；`SEQRA_FRAME_AUDIT_PASSED`、`SEQRA_FRAME_CAPTURE_VERIFIED` | 3 次来源捕获、2 次锚点解析、3 次关闭；content_mounts=0、content_unmounts=0；1.3 倍祖先缩放及 fallback 通过 |
| `bash scripts/verify-mac-core-reliability.sh` | 0；`SEQRA_MAC_CORE_TESTS_PASSED`、`SEQRA_MENU_UNDO_TESTS_PASSED` | 核心行为、编辑提交、撤销/重做及原生菜单 |

保留的诊断：最初原画布性能插桩未适配新锚点类型，构建失败；适配后原断言通过。最终 E5 首次运行失败于“actual audit window owns keyboard focus”，同一命令重试通过，未修改/放宽其焦点断言。早期翻转采样曾在动画期间截图，产生 216–352ms 主线程阻塞；这些探索结果不用于上表，最终测试只在动画前后截图，并保留原始布局/角度/拆除事件。

未验证：GPU 最后呈现帧、FPS、真人主观流畅度、完整 VoiceOver/Tab 操作；打开详情后改变窗口尺寸或改写任务标题导致来源高度变化的跟随行为不在本次范围。既有来源冻结策略未扩大修改。

## 证据

持久证据目录：`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-small-card-flip-2026-10-13`。

其中 `before` / `after` / `reduced` 保存日志、截图、源码哈希和逐样本几何 JSON（gzip 无损压缩）；`comparison.json` 为同一数据集汇总，`regressions` 为最终原画布/E5/Core 日志，`diagnostics` 保留失败输出。`SHA256SUMS` 覆盖全部证据文件。构建缓存、测试数据库与产品数据均未归档。

原始临时根目录：before `/tmp/seqra-card-flip.dyNbUn`；after `/tmp/seqra-card-flip.2JeHl2`；reduced `/tmp/seqra-card-flip.oUpTtE`；画布 `/tmp/seqra-space-performance.bNo3Bs`；E5 `/tmp/seqra-frame-capture.2HgXvC`；Core `/tmp/seqra-mac-core.e1MGAR`。
