# Seqra Android 1.5.1 Release Notes

## 版本信息

- App 名称：序格 Seqra
- Android 版本：1.5.1
- Release Commit：`4e795e1b`
- Release Tag：`seqra-android-1.5.1`

## 功能完成情况

### 核心任务

- Dashboard 看板
- Todo 待办
- Today 今日任务
- Summary 任务总结

### 同步

- QR 配对
- 局域网（LAN）同步
- Pull 拉取
- Push 推送
- 配对 Profile 管理

### 冲突处理

- Conflict Snapshot 冲突快照
- Pending Conflict Queue 待处理冲突队列
- 冲突检测
- 冲突解决

### UI 与设计系统

- iOS Fidelity 视觉对齐
- Flat Glass Design 组件语言
- Theme System 外观系统
- 深色、浅色、跟随系统主题
- Seqra Launcher Icon

### 交互与响应式

- TaskCard 左滑删除
- Today 左滑移除
- Compact、Medium、Expanded 响应式布局

### 设置

- 通知设置
- 关于我们
- 外观设置

## 技术稳定性

Android 1.5.1 发布收口保持现有跨端兼容边界：

- 未修改 Server API。
- 未修改同步协议。
- 未修改 Task schema。
- 未修改数据库结构。

## 验证记录

- `assembleDebug`：PASS
- `testDebugUnitTest`：PASS
- `lintDebug`：PASS
- `git diff --check`：PASS

## 已知限制

- 手机端暂不提供备份、导入或导出。
- 暂无云同步能力。
- 通知目前为本地通知，不包含服务器推送。

## Git 状态

Release Commit `4e795e1b` 已由 annotated tag `seqra-android-1.5.1` 标记。发布整理提交仅包含本 Release Summary 文档；tracked files 保持 clean。
