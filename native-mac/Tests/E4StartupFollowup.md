# E4 首次布局收尾优化

2026-10-13，`codex/mac-native-audit-debt`。基线 `ca79e2bd5b7a9b5f8dc0973bb76a8de3b3806b38`；不合并、不推送、不发布，不改版本、签名或安装包。生产改动只在 `SpacePage.swift` 的测量收尾任务。

首次创建的画布没有旧的布局值参与变化动画，但此前完整测量后也要等待260ms。现在仅generation 0在当前偏好回调结束后异步收尾；后续失效仍等待260ms，覆盖原220ms布局动画。异步任务检查取消状态、代号和全部observer的测量完整性。`Task.yield()`不被当成渲染屏障；正确性依靠这些守卫以及下述真实几何/生命周期回归。

## 同数据集前后对比

600任务、12分支、6未分配、固定ID与日期；数据SHA256仍为 `d04beebfa8cd64a9639819a26e0aaa3980207cbd255ca7968b977c154574f4a5`。窗口1100×800，两版均显式固定seqraPurple主题、画布模式、显示完成、自动分支色及应用内reduceMotion=false，不改系统偏好。每版构建一次后串行启动5个新进程，每次独立临时home/data/frames，并清理已校验的audit偏好域。不是清空OS缓存后的磁盘冷启动。

运行命令：

```bash
bash scripts/verify-mac-space-performance.sh --source-ref ca79e2bd5b7a9b5f8dc0973bb76a8de3b3806b38 --startup-runs 5
bash scripts/verify-mac-space-performance.sh --startup-runs 5
```

每组5次均 `SEQRA_SPACE_STARTUP_TESTS_PASSED`。原始目录 `/tmp/seqra-space-performance.TyuKns`（before）、`/tmp/seqra-space-performance.yPkw1Y`（after）；汇总 `/tmp/seqra-e4-cold-start/comparison.json`。两组fixture与插桩源码SHA256完全相同，仅SpacePage源码不同。统计如下，单位ms：

| 指标 | 改前中位数（min–max） | 改后中位数（min–max） |
| --- | ---: | ---: |
| 原入口initial计时，含原有固定等待 | 733.471（722.678–831.072） | 528.365（524.518–544.106） |
| 创建host前开始，首个完整600来源frame | 463.528（434.083–493.311） | 446.184（436.131–451.640） |
| 首次完整600项测量 | 569.431（536.307–619.009） | 551.079（538.309–553.143） |
| 首批可视重卡集合全部匹配 | 697.864（663.954–753.401） | 669.288（659.564–670.116） |
| 测量冻结回调 | 1042.037（1039.259–1187.993） | 771.534（757.366–775.633） |
| 测量背景实际全部卸除 | 1081.470（1068.679–1213.258） | 794.187（782.511–800.112） |
| 完整来源+可视重卡+背景卸除同时满足 | 1081.480（1068.686–1213.265） | 794.192（782.515–800.122） |

原口径减少205.106ms（约28.0%）；新增完整收尾观测减少287.288ms（约26.6%）。原计时从设置window.contentView之后开始，且含350+50ms固定等待，不能与从host创建前开始的新时钟直接相减。新的各阶段时间取自实际偏好或onAppear/onDisappear回调，固定等待未缩短。5+5性能样本之后，日志字段进一步区分appReduceMotion与effectiveReduceMotion；这只是补充系统状态观测，不混换已有时间样本。

重卡收益保持：所有10次均600个完整槽位、96张挂载重卡、600个测量背景已出现且最终全部卸除，reader重现0。逐UUID比较10次的600个初始frame，四坐标容差0.01完全一致；与改前260ms版独立比较，避免“错误占位也可能稳定”造成假通过。所有运行冻结时到原等待结束的frame漂移0。初始卡片body1296、世界坐标读取2304在两版相同：本次主要移除多余的收尾等待，没有声称省掉首次600卡测量或提升首帧/FPS。

旧报告473/707ms未记录主题状态，不能混入新组；它们仍作为历史样本保留。本轮固定主题只作用于独立audit夹具，未修改产品默认主题或界面。

## 交互与回归证据

本轮的测试应用都要求唯一`com.seqra.audit.*` bundle，SQLite和文件输出使用临时目录，不运行产品ID的Debug包。

| 命令 / 断言 | 实际输出 | 证据 |
| --- | --- | --- |
| `bash scripts/verify-mac-space-performance.sh --source-ref ca79e2b` | exit0，`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | before-full.log；原始 `/tmp/seqra-space-performance.al9T9t` |
| `bash scripts/verify-mac-space-performance.sh --native-input` | exit0，`SEQRA_NATIVE_CANVAS_INPUT_TESTS_PASSED`、`SEQRA_SPACE_PERFORMANCE_TESTS_PASSED` | after-native.log；原始 `/tmp/seqra-space-performance.KY5hIT` |
| 两版全部frame及相机/连线输入比较 | 11个阶段 `max_drift=0.0`，`CAMERA_AND_CONNECTOR_INPUTS_IDENTICAL phases=11` | full-geometry-comparison.log；600任务，隐藏完成时513任务 |
| 30次平移 | `bodies=0 metrics=0 queries=0 cards=24 worldReads=0 mounted=113` | after-native.log；保留E3/E4已取得的派生隔离和卡片裁剪收益 |
| `bash scripts/verify-mac-core-reliability.sh` | exit0，`SEQRA_MAC_CORE_TESTS_PASSED`、`SEQRA_MENU_UNDO_TESTS_PASSED` | core.log；原始 `/tmp/seqra-mac-core.pYP4l9` |
| `python3 /tmp/seqra-e4-cold-start/controller-mutation/run.py` | 原样Swift6编译/运行exit0、10条PASS；仅删除取消检查后编译exit0、运行exit1 | controller-mutation/README.md、commands-and-results.json、original-run.log、mutant-run.log |

几何阶段包含初始、平移、根卡可见、130%/50%/重置、标题更新、离屏标题/状态/顺序更新、隐藏/恢复完成项、列表返回。真实原生事件覆盖Command缩放、滚轮累计位移、中键、小地图、普通系统拖放与拖动中源卡越过overscan后的保活/SQLite落库、滚动条显隐、PageDown/PageUp与document responder保持。人工查看本轮画布与列表截图，可见卡片、日期、工具栏、列表对齐与小地图保持正常；没有测首帧呈现时间、GPU帧率或真人VoiceOver。

控制器回归实际覆盖完整测量后卸除、迟到observer升代、拒绝旧代、移除未测observer、同代旧任务取消、新增缺测observer阻止初次收尾、后续动画窗口内继续测量。反证仅在临时源码中去掉`!Task.isCancelled`，明确于`superseded same-generation freeze tasks detach only once`失败；生产代码未被反证修改。CLI首次未指定SDK的标准库查找失败也保留；显式使用当前Xcode SDK及工程macOS14 target后才计作编译通过。

本次没有重跑服务端、打包及iOS契约测试，因为没有修改同步或打包代码。End在上一轮新旧实现中均不滚动，Home及键盘到末行、完整VoiceOver/Tab焦点链仍未验证；本轮没有新增这些产品行为。

## 逐项交付与边界

[E4-首次布局] 完成 | SpacePage.swift；Manual/SpaceCanvasPerformanceValidation.swift；instrument-mac-space-performance.py；verify-mac-space-performance.sh及本报告 | 上述5+5启动、前后完整画布、原生输入、V-core、取消守卫反证 | 原口径中位数733.471→528.365ms；实际测量背景卸除1081.470→794.187ms；重卡96/600、平移后113/600保持；11阶段frame零差异；两项原生入口与Core/menu PASS | 主要减少收尾等待，不代表首次600卡测量CPU成本下降或首帧/FPS提升；旧473/707ms不混样。

生产diff为单个收尾分支9行新增/4行删除，无重排。只读边界检查输出：`PROTECTED_ARTIFACTS_UNCHANGED files=1067`（size/mtime）、`ARCHIVE_SHA256_VERIFIED files=126 bytes=75710670`、`PROTECTED_SOURCE_AND_DELIVERED_PATHS_UNCHANGED`、`MAIN_UNCHANGED c548e75`、`NO_ADDED_PRODUCTION_TRY_BANG_TRY_OPTIONAL_FATALERROR`、`DIFF_WHITESPACE_CHECK_PASSED`。本轮Debug和Release产品偏好size/mtime/SHA256均未变，只归档这些元数据，不归档偏好内容。这不追溯覆盖上一轮已披露的偏好变化限制。

持久证据：`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-e4-startup-2026-10-13`，96文件 / 4776014字节，逐文件源/副本SHA256一致。清单`SHA256MANIFEST.json`的SHA256为`f555da361e89cbcfacf1a01ba3e223e545f0a26603103f86d5327c9ab6c49750`。归档保留全部5+5样本、完整前后几何、原生事件与截图、Core/menu、正反证源码与命令、边界核对，排除数据库、偏好内容、应用二进制和构建缓存。
