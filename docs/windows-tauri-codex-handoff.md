# Seqra Windows Tauri — Codex 交接文档

## 2026-10-12 当前状态

Windows 开发分支为 `codex/windows-2.8-desktop-parity`，版本 2.8.1，已合并本地 `main@c548e75` 并同步 Mac 本轮五项交互。当前实现与验证以 [Windows README](../windows-tauri/README.md) 和 [2.8.1 交付记录](verification/Seqra-Windows-2.8.1/README.md) 为准。以下旧环境表保留作历史记录。

## 一、环境速览

| 项目 | 值 |
|------|-----|
| **仓库** | `https://github.com/pan1473011525-hue/seqra-native.git` |
| **当前分支** | `main` |
| **工作区状态** | 干净（仅 `reasonix.toml` 未跟踪） |
| **最新 commit** | `3f3805d6` feat(windows): add task sorting controls |
| **Windows 代码位置** | `windows-tauri/` |
| **构建产物** | `安装包/Seqra-1.1.4-dev-windows-x86_64.exe`（10MB PE32+ GUI） |
| **版本号** | `1.1.4-dev`（Mac 主线 `1.5.1`） |
| **开发约束文档** | `docs/windows-tauri-development-spec.md`（**每轮开发前必读**） |

---

## 二、技术栈

```
windows-tauri/
├── src/                          # React 18 + TypeScript + Vite 8 前端
│   ├── App.tsx                   # 主界面（~700行）
│   ├── main.tsx                  # React 入口
│   ├── types.ts                  # PlannerTask, PlannerData, BackupInfo 等类型
│   ├── styles.css                # 全局样式（OKLCH 色板）
│   ├── data/mockPlannerRepository.ts  # 浏览器开发用 mock 数据
│   ├── repositories/plannerRepository.ts  # Tauri invoke / localStorage 双模式数据层
│   └── components/
│       └── TaskCard.tsx          # 任务卡片组件（201行，独立文件）
├── src-tauri/                    # Rust 后端
│   ├── Cargo.toml                # 依赖：tauri 2, rusqlite, serde, chrono, uuid, tauri-plugin-dialog
│   ├── tauri.conf.json           # 窗口 1440×920, productName "序格"
│   ├── capabilities/default.json # 权限：core:default, dialog:default
│   ├── icons/icon.ico            # Windows 图标
│   └── src/
│       ├── main.rs               # 入口（含 windows_subsystem = "windows"）
│       ├── lib.rs                # 8 个 Tauri command + plugin 注册
│       ├── db.rs                 # SQLite CRUD + 备份（rusqlite bundled）
│       └── schema.rs             # 5 张表（users/projects/tasks/modules/sync_state）
├── scripts/
│   ├── package-windows-from-macos.sh  # macOS 交叉打包脚本（--no-bundle）
│   └── package-windows.ps1            # Windows 原生打包
├── package.json                 # npm scripts + @tauri-apps/api, @tauri-apps/plugin-dialog
└── vite.config.ts               # Vite 配置（port 1420, es2020）
```

---

## 三、Rust 后端命令清单（全部 8 个）

| 命令名 | 参数 | 返回 | 前端是否调用 |
|--------|------|------|-------------|
| `load_planner_data` | 无 | `PlannerData { tasks, modules }` | ✅ App 初始化 |
| `save_planner_data` | `{ data: PlannerData }` | `()` | ✅ 所有编辑操作 |
| `export_planner_json` | 无 | `String`（JSON） | ⚠️ 保留未用 |
| `import_planner_json` | `{ json: String }` | `()` | ⚠️ 保留未用 |
| `export_planner_json_to_file` | `{ path: String }` | `()` | ✅ 导出（native dialog） |
| `import_planner_json_from_file` | `{ path: String }` | `()` | ✅ 导入（native dialog） |
| `create_manual_backup` | 无 | `BackupInfo` | ✅ 备份按钮 |
| `list_backups` | 无 | `Vec<BackupInfo>` | ✅ 备份列表弹窗 |

**注意**：`BackupInfo` 序列化用 snake_case（`file_name`, `file_size`, `created_at`），前端 TypeScript 类型已对齐。

---

## 四、前端组件结构（App.tsx 内部组件）

| 组件 | 位置 | 说明 |
|------|------|------|
| `App` | 主函数 | 所有 state + handlers |
| `Brand` | 左上角品牌区 | "序"字 CSS mark + "序格" |
| `ModuleButton` | 侧栏模块列表 | 带数量 badge + 编辑/删除图标 |
| `CompactMetric` | 总结栏 | 指标数字卡片 |
| `TaskCard` | `components/TaskCard.tsx` | 完整卡片（header + 2×2 meta + note + hover rail） |
| `TaskDialog` | Modal | 新增/编辑任务表单 |
| `ModuleModal` | Modal | 新增/重命名/删除模块 |
| `BackupListModal` | Modal | 备份文件列表 |
| `SortDropdown` | 顶部工具栏 | 排序字段 dropdown + 方向按钮 |
| `EmptyState` | 任务网格 | 空状态引导 |

---

## 五、主界面布局（固定结构，不得调整）

```
┌──────────────────────────────────────────────────┐
│ 左侧栏 260px          │ 工作区                    │
│                       │                          │
│ 1. 品牌区（序格）      │ 标题 "本周工作"           │
│ 2. 周期视图 周月季度全览 │ 周日期条 一二三四五六日     │
│ 3. 日历周期 ←今天→    │ [排序▾] [↑↓] [🌙] [速览│默认] [📅] │
│ 4. 快速查看 4图标     │                          │
│ 5. 工作辅助            │ 总结栏 周期工作│推进中│已完成 │
│    - 今日任务(disabled) │                          │
│    - 任务总结(disabled) │ 任务卡片网格             │
│ 6. 搜索               │ ┌────┐ ┌────┐ ┌────┐   │
│ 7. 模块列表+数量胶囊    │ │卡片│ │卡片│ │卡片│   │
│ 8. 个人数据（导出导入备份）│ └────┘ └────┘ └────┘   │
│                       │                    [+]   │
└──────────────────────────────────────────────────┘
```

---

## 六、已实现功能

| 功能 | 状态 |
|------|------|
| 任务 CRUD（增删改查） | ✅ |
| 日期切换（周/月/季度/全览） | ✅ |
| 快速查看（当前/过往/已完成/回收站） | ✅ |
| 搜索（标题/模块/负责人/状态/便签） | ✅ |
| 模块筛选 + 管理（Modal 新增/重命名/删除） | ✅ |
| 双密度卡片（速览/默认） | ✅ |
| 任务卡片（header + 2×2 meta grid + 便签 textarea + hover rail） | ✅ |
| 拖拽排序 + 上移/下移 | ✅ |
| 排序控件（7 种字段 + 方向切换） | ✅ |
| JSON 导出（原生保存对话框） | ✅ |
| JSON 导入（原生打开对话框） | ✅ |
| SQLite 备份创建 | ✅ |
| 备份列表查看 | ✅ |
| Toast 通知（成功/错误） | ✅ |
| 空状态引导 | ✅ |
| 回收站（软删除/恢复/永久删除） | ✅ |

## 七、占位/disabled 功能

| 功能 | 当前行为 | toast 文案 |
|------|---------|-----------|
| 今日任务（侧栏工作辅助） | disabled 按钮 | "今日任务功能将在后续版本同步" |
| 任务总结（侧栏工作辅助） | disabled 按钮 | "任务总结功能将在后续版本同步" |
| 夜间模式（顶部工具栏） | disabled 按钮 | "夜间模式将在后续版本同步" |

---

## 八、构建命令

```bash
# 在 macOS 上交叉编译 Windows 版本
cd /Users/monarch/Documents/工作快速排期
npm run dist:win:mac-cross

# 等价于：
# 1. cd windows-tauri
# 2. npm install
# 3. tsc --noEmit
# 4. vite build
# 5. npx tauri build --runner cargo-xwin --target x86_64-pc-windows-msvc --no-bundle
# 6. 产物复制到 安装包/

# Rust 环境
export PATH="$HOME/.cargo/bin:$PATH"
# cargo-xwin 0.23.0, rustc 1.96.0, x86_64-pc-windows-msvc target
```

**产物**：`安装包/Seqra-1.1.4-dev-windows-x86_64.exe`（10MB PE32+ GUI，portable exe，无需安装）

**注意**：macOS 26.5.2 上 NSIS（makensis）无法使用，因此用 `--no-bundle` 跳过安装器制作。产物是 portable exe。如需 NSIS 安装器，需在 Windows 实机上执行 `npm run tauri:build`。

---

## 九、关键约束（来自 docs/windows-tauri-development-spec.md）

1. **禁止** 使用旧分支 `feature/windows-tauri-app`
2. **禁止** 将 `cargo xwin build` 裸 exe 当作正式产物（必须用 `tauri build`）
3. **禁止** 显示 "Windows Tauri 版"
4. **禁止** 改左侧栏 8 分区顺序
5. **禁止** 把备份/导入导出放成主功能区
6. **禁止** 做只有 Windows 有、Mac 没有的主界面结构
7. **禁止** 引入大型 UI 框架（MUI, Ant Design 等）
8. **禁止** 未确认就改数据库 schema
9. **禁止** 在未稳定本地体验前做 LAN 同步
10. **禁止** 无效按钮无 toast 提示
11. **禁止** `console.error` 替代用户可见错误
12. **禁止** `toISOString().slice(0, 10)` 生成本地日期
13. **禁止** 跳过 `npm run build` 直接 `cargo xwin build`
14. **禁止** 改 Mac/iOS 代码
15. **禁止** 覆盖 `note_color`/`sort_order` 等 desktop-only 字段

**每轮开发流程**：查 spec → 查 Mac 对应实现 → 查 Windows 当前实现 → 最小改动 → tsc + vite + cargo check + tauri build → 实机验证

---

## 十、开发历史（main 分支 Windows 相关 commit）

| commit | message | 轮次 |
|--------|---------|------|
| `3f3805d6` | feat(windows): add task sorting controls | 排序控件 |
| `15257199` | feat(windows): use native file dialogs for json import export | 原生文件对话框 |
| `e145ee3e` | docs(windows): add Tauri development alignment spec | 约束文档 |
| `74a22071` | refactor(windows): align task card layout with mac design | 卡片重构 |
| `90aad2b7` | refactor(windows): align main layout with mac app shell | 主界面对齐 |
| `78e6bf80` | feat(windows): add import export backup and basic feedback UI | 基础工具 |
| `48c34ebc` | fix(windows): use Tauri build, hide console, fix packaging script | 构建修复 |
| `000ddb5a` | fix(windows): use local timezone date strings | 时区修复 |

---

## 十一、下一阶段建议

按 `docs/windows-tauri-development-spec.md` 第 13 章优先级：

1. ✅ 排序控件（已完成）
2. ✅ JSON 导出原生对话框（已完成）
3. **设置页框架**（下一个推荐任务）— 新建 Settings 视图，收纳备份/导入导出/关于
4. 深色模式基础
5. 今日任务（每日看板）

---

## 十二、快速上手检查清单

- [ ] `git checkout main && git status`（确认干净）
- [ ] 阅读 `docs/windows-tauri-development-spec.md`
- [ ] `cd windows-tauri && npm install && npx tsc --noEmit && npx vite build`
- [ ] `export PATH="$HOME/.cargo/bin:$PATH" && cd windows-tauri/src-tauri && cargo check`
- [ ] `npm run dist:win:mac-cross`（完整交叉编译）
- [ ] 将 `安装包/Seqra-1.1.4-dev-windows-x86_64.exe` 复制到 Windows 实机验证
