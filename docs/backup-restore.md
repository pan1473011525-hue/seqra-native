# Backup & Restore: 序格 Seqra Mac App

**状态：底层能力已完成，UI 入口待实现。**

SQLiteBackupService 已提供完整的备份/恢复底层能力，但目前没有用户可操作的 UI 入口。

---

## 当前能力（已实现）

| 能力 | 方法 | 说明 |
|------|------|------|
| 每日自动备份 | `createDailyBackupIfNeeded(keepLatest:)` | App 启动时自动执行 |
| 手动备份 | `createManualBackup(keepLatest:)` | 可调用，无 UI |
| 备份校验 | `validateBackup(at:)` | 只读 immutable 模式校验 |
| 恢复前保护备份 | `createPreRestoreBackup()` | 恢复前强制备份当前主库 |
| 恢复核心流程 | `restoreFromBackup(at:)` | 6 步安全恢复 |
| 备份列表 | `listBackups()` | 返回所有备份文件信息 |
| 自动清理 | `pruneBackups(keepLatest:)` | 保留最新 14 个备份 |
| 备份目录 | `~/Library/Application Support/Seqra/backups/` | 1.1.3 会从旧 `小马排期` 目录复制迁移。 |

## 6 步恢复流程（已实现）

```
Step 1: validateBackup(at:)       → 只读 immutable 校验
Step 2: createPreRestoreBackup()  → 强制保护备份当前主库
Step 3: database.close()          → 关闭 SQLite 连接
Step 4: replaceMainDatabase()     → 清 wal/shm → move 主库 → copy 备份
Step 5: database.open()           → 重新打开 SQLite
Step 6: 校验恢复后主库             → integrity_check + 表检查 + 行计数
```

## 下一步 UI 计划（待实现）

### 1. 备份列表 UI

- 在 Mac App 侧边栏或独立设置窗口中显示备份列表。
- 列表项展示：文件名、时间、文件大小、类型（自动/手动/恢复前）。
- 复用 `listBackups()` 方法。

### 2. 校验备份按钮

- 每个备份项旁提供一个"校验"按钮。
- 显示校验结果：✅ 通过（tasks: N, modules: M）或 ❌ 失败原因。
- 复用 `validateBackup(at:)` 方法。

### 3. 恢复备份二次确认

- 用户选择备份文件后，显示确认对话框：
  - "即将从备份恢复，当前数据将被替换。"
  - "系统会自动创建恢复前保护备份。"
  - "此操作不可撤销，是否继续？"
- 确认后调用 `restoreFromBackup(at:)`。

### 4. 恢复前强制 createPreRestoreBackup()

- `restoreFromBackup(at:)` 内部已强制执行此步骤。
- 不需要 UI 额外处理，方法本身保证。

### 5. 恢复后 reload PlannerStore

- 恢复成功后，必须通知 PlannerStore 重新加载数据。
- 建议通过 `PlannerStore.reloadFromRepository()` 或 App 重启方式。
- 确保 UI 显示的卡片和列表反映恢复后的数据。

## 实现约束

- 备份恢复 UI 应放在 App 侧边栏"个人数据"区域或独立设置页。
- 不改变现有任务卡片/看板交互。
- 恢复操作应阻塞 UI（显示进度），直到 restore 完成。
- 恢复失败时必须显示明确错误信息（含 preRestoreBackupURL）。
