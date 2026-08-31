# Seqra 2.4.0 升级实现报告

> 完成日期：2026-08-31
> 范围：macOS、iOS、共享 LAN server
> 版本：`2.4.0`（Apple build `240`）

## 1. 交付结论

用户选定的 P0/P1 1、2、3、5、6、7、8，以及 P2 中除 iPad 专项适配外的改造均已完成。macOS 与 iOS Release 构建通过；DMG 已完成镜像、签名结构、内嵌运行时和打包后 HTTPS 回归；IPA 已完成结构、架构、版本和最低系统版本验证。

本轮遵循 Seqra 的原生工具设计原则：核心信息优先、减少含糊动作、保留稳定导航和本地数据安全。没有引入营销式装饰、额外仪表盘或 iPad 分栏结构。

## 2. 实现情况

| 范畴 | 实现 | 状态 |
|---|---|---|
| iOS 普通同步 | 全量替换改为 preserve-local merge；待上传、待删除、冲突和未同步记录不被普通拉取清除 | 完成 |
| 高级覆盖 | “以电脑数据覆盖”移入高级同步；显示风险与待上传数量，二次确认，先备份 SwiftData 与同步队列 | 完成 |
| 配对授权 | 生成配对码只允许携带桌面实例令牌的 loopback 请求；安全随机码、一次性消费、按来源与码限流 | 完成 |
| 传输安全 | 桌面 HTTP 与 LAN HTTPS 分离；二维码携带证书 SHA-256；iOS 首次与后续请求执行证书固定 | 完成 |
| 请求安全 | P-256 请求签名增加时间窗和 SQLite 持久 nonce；重复请求返回 409 | 完成 |
| localhost 边界 | 健康检查外的本机业务 API 要求随机桌面令牌；CORS 改为受信任本地来源允许列表 | 完成 |
| 协议协商 | server、macOS、iOS 统一 wire v5，公开 minimum/maximum/capabilities；拒绝旧版和未知高版 | 完成 |
| macOS 服务治理 | 记录自身 PID；停止前校验命令属于 Seqra server，不再终止端口上的陌生进程 | 完成 |
| iOS 迁移恢复 | 移除 `fatalError` 和强制容器初始化；失败进入恢复页，可重试、导出诊断或将旧库隔离后重建 | 完成 |
| 数据保护 | 同步队列文件提高到首次解锁后的完整文件保护；覆盖和迁移快照均为原子写入/移动 | 完成 |
| 信息交互 | 主入口统一为“同步手机与电脑”；单独提供“立即上传手机修改”；显示待上传数量与最近成功时间 | 完成 |
| 可访问性 | 底栏保持可见并暴露选中语义；图标按钮、任务行与滑动动作补齐 VoiceOver 名称和动作 | 完成 |
| Dynamic Type | 主要字体 token 使用系统 text style；任务/重点卡片由固定高度改为最小高度与内容驱动 | 完成 |
| 主题对比度 | 两端次级/三级文本改为实心派生色；语义文字色分明暗模式；六主题自动验证 ≥ 4.5:1 | 完成 |
| macOS 响应式 | 最小窗口改为 860×620；窄宽度收起 Context Panel 并压缩侧栏 | 完成 |
| 性能 | 更新、删除、冲突、空间与每日安排队列加入进程内缓存，减少 SwiftUI 重绘中的重复解码 | 完成 |
| 架构 | 抽出 `SeqraSecureSession` 与 `WorkspaceMergeService`，同步和证书边界不再继续堆入根视图 | 完成 |
| 版本与文档 | macOS、iOS、server、根 package、README、架构说明和 changelog 统一到 2.4.0 | 完成 |
| macOS 详情操作区 | 双按钮移出滚动文档并按右栏几何中心固定悬浮；操作条 288×32pt、按钮各 139pt、间距 10pt、左右各 16pt。透明度由实际内容底边是否越过按钮顶边决定，而非内容总高度；48pt 尾部安全区保证末尾内容可完整滚出遮挡。修复右移与回收站右缘裁切，并补齐编辑 Lucide 图标 | 完成 |
| iOS 字体系统 | 页面标题增加宋体候选链与 serif 兜底；正文、元信息和导航使用有最大字号约束的 Dynamic Type | 完成 |
| iOS 信息密度 | 卡片高度、内边距、标题和辅助文字整体收紧；元信息按可用宽度自动选择一行或两行 | 完成 |
| iOS 导航与设置 | 底栏缩减视觉高度并与内容分区；“我的”页列表、图标底板和分组间距统一收口 | 完成 |
| 跨端控件语言 | iOS 与 macOS 统一为卡片 12pt、控件 8pt、选择块 6pt；共享主/次/危险按钮及分段选择器 | 完成 |
| iOS 二级导航 | 绕开 iOS 26 强制圆形 Liquid Glass 返回键，六类二级页使用应用自有 8pt 返回控件 | 完成 |

## 3. 安全模型变化

```text
macOS App ── HTTP 127.0.0.1:3100 + desktop token ──┐
                                                   ├─ shared Express routes / SQLite
iPhone ── HTTPS LAN:3101 + cert pin + device signature + nonce ─┘
```

- 桌面令牌、TLS 私钥/证书和 PID 运行时生成在 `~/Library/Application Support/Seqra/security/`，没有进入 DMG。
- 同一签名 nonce 在五分钟窗口内只能登记一次；设备被移除或签名错误时拒绝访问。
- 2.4.0 的安全传输与 wire v5 是强制边界；从旧版升级后手机需要使用 Mac 新二维码重新配对。

## 4. 验证记录

| 验证项 | 结果 |
|---|---|
| macOS arm64 Release 构建 | 通过 |
| iOS generic iphoneOS arm64 Release 构建 | 通过 |
| server 旧库迁移 / schema 8 | 通过 |
| sync v5 正常流程与 v6 拒绝 | 通过 |
| 本机令牌、远程配对阻断、重复 nonce | 通过 |
| HTTPS、二维码证书指纹与配对链路 | 通过 |
| 最终 DMG 内嵌 Node/server HTTPS 端到端 | 通过 |
| 六套主题 WCAG AA 自动验证 | 通过 |
| iOS 普通合并/危险覆盖/无崩溃恢复源代码契约 | 通过 |
| iOS 默认字号模拟器视觉回归 | 通过；宋体标题、完整状态、紧凑卡片和底栏分区符合预期 |
| iOS XXXL Dynamic Type 回归 | 通过；核心操作、标题和元信息保持可读，无底栏覆盖 |
| iOS 控件逐页视觉回归 | 通过；今日、任务、周期、数据、空间、“我的”及二级返回控件语义一致 |
| macOS 长/短详情操作区构建、边界与实机 UI 回归 | 通过；短任务、长但未遮挡任务和滚动到底部 UI 状态均保持相同坐标与 288×32pt 几何，按钮各 139pt、间距 10pt、左右各 16pt；遮挡阈值按“实际内容底边（扣除 16pt 容器留白）越过按钮顶边”验证，未遮挡为 100%，真实遮挡为 78%，悬停或滚出遮挡区后恢复 100%；末尾内容完整停在按钮上方，回收站右缘与编辑图标显示正常 |
| 根仓库与 iOS 仓库 `git diff --check` | 通过 |
| DMG `hdiutil verify` | checksum VALID |
| DMG App 版本 / build | 2.4.0 / 240 |
| DMG ad-hoc 签名结构 | `codesign --verify --deep --strict` 通过 |
| DMG 敏感文件扫描 | 未包含 sqlite、token 或 TLS 私钥 |
| IPA ZIP/Payload 结构 | 通过 |
| IPA 可执行文件 | Mach-O arm64 |
| IPA 版本 / build / MinimumOSVersion | 2.4.0 / 240 / iOS 18.0 |

## 5. 交付产物

| 产物 | 大小 | SHA-256 |
|---|---:|---|
| `安装包/序格-2.4.0-arm64.dmg` | 60,100,150 bytes | `d5e8b05ac01ebb64aa91c8ad2d79dd51520a939886aabd65ed9a99d9271bfc44` |
| `安装包/Seqra-iOS-2.4.0.ipa` | 3,612,190 bytes | `d0702c4c8300b02ebcabf7734be99c77f389d1c8d509c6fe68e8c6d8ba9382a5` |

## 6. 发布边界

- 本机没有有效 Apple 代码签名身份或 provisioning profile。DMG 因此使用 ad-hoc 签名且未公证；IPA 是未签名 Release 归档，不能直接安装到未越狱普通 iPhone，需使用对应开发团队证书与描述文件重签。
- 这是用户明确排除 Developer ID/正式签名项后的预期交付状态，不影响源代码、Release 编译和包结构验证结果。
- 按范围未实施 iPad 专项布局、SQLCipher/字段级数据库静态加密，也没有修改 Windows/Android 产品逻辑。
- 未执行 App Store/TestFlight 上传、Apple 公证或真实双机手工 UI 验收；这些需要有效开发者凭据和目标设备。

## 7. 关键文件

- 升级步骤：`docs/Seqra-2.4.0-Upgrade-Optimization-Plan.md`
- 更新日志：`CHANGELOG.md`
- server 安全材料：`server/src/securityMaterial.js`
- server 权限与防重放：`server/src/middleware/securityGuard.js`、`server/src/security.js`
- iOS 证书固定：`seqra-ios/Seqra-iOS/Network/SeqraSecureSession.swift`
- iOS 安全合并：`seqra-ios/Seqra-iOS/Network/WorkspaceMergeService.swift`、`SyncService.swift`
- iOS 恢复：`seqra-ios/Seqra-iOS/SeqraApp.swift`、`StorageMigrationSafety.swift`
- iOS 字体与密度：`seqra-ios/Seqra-iOS/SeqraIOSTheme.swift`、`ContentView.swift`、`TodayScreen.swift`、`MineScreen.swift`
- macOS 服务治理：`native-mac/Seqra/SettingsView.swift`、`ServerConnectionService.swift`
- macOS 详情宽度：`native-mac/Seqra/ContextPanelView.swift`
- 构建脚本：`scripts/package-native-mac.sh`、`scripts/package-ios-ipa.sh`
