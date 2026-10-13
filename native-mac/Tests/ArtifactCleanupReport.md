# macOS 中间产物清理记录

日期：2026-10-13。基线：`main` / `b917075`，版本仍为 2.8.3 / 287。

用户授权清理历史中间产物，并额外确认删除 2.8.1、2.8.2、2.8.3 交付目录中的裸 `.app`，保留 DMG。本次没有修改应用界面、数据层、同步、签名、公证、内嵌 Node 或其他平台代码。

## 结果

- 按冻结的具体路径清单清理 **1,032 个**构建/缓存目录，包含 **89 份**临时 macOS `.app`；清单内剩余路径为 0。另删除用户确认的 **3 份**交付目录 `.app`，共 92 份历史应用副本。
- LaunchServices 最终只登记一份 macOS 序格：`/Applications/序格.app`。仅注销对应临时/失效路径，未重置 LaunchServices、Dock 或启动台；原有 24 条 iOS 登记保留。**本次没有打开启动台进行视觉验收。**
- 可用空间从 317,440,000,000 增至 351,846,400,000 字节，约增加 **32.04 GiB**。这是实测系统可用空间差值，受 APFS 共享块和同期后台活动影响，不作为精确的删除文件物理占用量。
- 清理后比对了 **64,748 个**保留证据文件；93 份原有 `.xcresult`、日志、截图、JSON 和源码快照保留。4 个无法确认归属、仅有测试日志的用户全局 DerivedData 目录未动。
- 安装包及已安装应用保护清单最终校验 **3,821 项**；已安装 `/Applications/序格.app` 未变，三个历史 DMG 字节未变。用户真实数据未纳入删除范围。

## 后续自动执行

规则写入根 `AGENTS.md` 和 `docs/seqra-development-rules.md` 第 8 节。构建、打包及 8 个 macOS 验证脚本统一调用 `scripts/mac-artifact-cleanup.sh`：成功、失败、INT/TERM 中断均尝试清理；保留原始失败状态，清理失败也明确返回错误。

清理工具仅接受本仓库 build 或 `/tmp/seqra-*` 中明确登记的构建子目录，拒绝越界、符号链接路径、运行中的应用/构建及包含用户数据库、DMG、Git 或测试证据的目标；先注销临时应用再删除。`KEEP_NATIVE_APP=1` 仍可供交互调试，但规则要求调试结束后清理。未改系统签名命令，未扫描删除全局 DerivedData。

## 实际验证

| 命令 / 检查 | 实际输出关键行 | 范围 |
| --- | --- | --- |
| `/usr/bin/python3 -I scripts/verify-mac-artifact-cleanup.py`（也可 `npm run verify:mac-artifact-cleanup`） | `Ran 30 tests`、`OK`、`SEQRA_MAC_ARTIFACT_CLEANUP_TESTS_PASSED tests=30` | 覆盖白名单、数据/证据保护、进程与注销失败、退出状态、中断及 relay 清理 |
| 隔离源码副本中 `./scripts/package-native-mac.sh` | `BUILD SUCCEEDED`；包内 Node/Express/SQLite/授权与 TLS、服务生命周期检查全部 `PASS`；`hdiutil ... is VALID`；`SEQRA_ARTIFACT_CLEANUP_PASSED targets=9` | 真正完成 Release 打包，退出后两份临时应用与构建缓存均消失；日志保留。测试 DMG 随后清除，未覆盖交付产物 |
| `npm run verify:mac-tests` | `Executed 61 tests, with 0 failures`；`SEQRA_XCTEST_PASSED`；`SEQRA_ARTIFACT_CLEANUP_PASSED targets=6` | 实际 XCTest 入口；退出后无 `.app`，`.xcresult` 和日志仍存在 |
| `node scripts/verify-version-tools.cjs`、`node scripts/verify-version.cjs` | `PASS packaging preflight precedes all artifact cleanup`；`SEQRA_VERSION_TOOLS_PASSED`；`SEQRA_VERSION_VERIFIED version=2.8.3 build=287` | 版本校验仍先于打包清理 |
| 修改的 shell 脚本 `bash -n`、`git diff --check` | 退出码 0，无诊断 | 语法和空白检查 |
| 交付文件校验 | 2.8.1：`../序格-2.8.1-arm64.dmg: OK`；2.8.2：`MANIFEST_VERIFIED 31`；2.8.3：`MANIFEST_VERIFIED 24` | DMG、保留文件及更新后的目录校验清单 |

真实打包隔离目录：`/tmp/seqra-cleanup-package-check/source`。XCTest 隔离目录：`/tmp/seqra-mac-tests.OuPick`。其他接入脚本本轮做语法和接入复核，没有逐个重复运行全部性能/手工验证。

## 保留的交付文件

| DMG | SHA256 |
| --- | --- |
| `安装包/序格-2.8.1-arm64.dmg` | `7a2e31fe975f892629d76213a4c648e797053eec2b2b85bae7b1bf4e59f638c3` |
| `安装包/Seqra-2.8.2/序格-2.8.2-arm64.dmg` | `a356dbe189306978031f8d57943aaa4d86b63841ea97305cd8b45c945e3c6b44` |
| `安装包/Seqra-2.8.3/序格-2.8.3-arm64.dmg` | `5a8c605589d72531d7d5ed313500fe89ba8a49a0b2418e72eb0c221a71a17945` |

三个版本目录均补充 `清理说明.md`。2.8.2 / 2.8.3 的旧 `SHA256SUMS.txt` 原字节、原时间保留为 `SHA256SUMS-before-app-cleanup.txt`，现用清单更新为实际保留文件；原应用文件清单与来源说明保留为 DMG 内应用的历史证据。2.8.1 原清单保持不变。

## 证据与限制

完整路径清单、前后保护文件哈希、应用注销记录、实际验证日志和源码差异归档在：

`/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12/verification-evidence-artifact-cleanup-2026-10-13`

原始执行记录：`/tmp/seqra-artifact-cleanup-c742k0lf`。归档大 JSON 使用 gzip，无应用包、缓存或测试数据库。

执行期间有两次被保留的诊断：首次遇到从未登记的应用 `-10814` 时，在任何删除前停止，之后仅允许此明确“未登记”状态；首次清理后校验因 `/tmp` 别名把工具自身文件纳入快照而失败，最终仅排除清单中列明的 6 个自产文件，其他 64,748 个证据文件全部校验通过。原快照与失败记录保留，没有把失败输出当作通过。
