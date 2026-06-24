# 小马排期 Windows Tauri 版

这是 Windows 版的新工程骨架，目标是用 Tauri 2.x + React + TypeScript 复刻当前 macOS SwiftUI 版的小马排期体验。

## 技术路线

- Tauri 2.x
- React + TypeScript + Vite
- SQLite 本地数据源
- 前端 UI 只能通过 Repository/命令边界访问数据，不直接读写 SQLite 或 JSON

## 当前阶段

- 已建立独立工程目录，不影响 `native-mac/`。
- 已搭建静态 UI 复刻：侧栏、周期切换、周按钮、速览/默认切换、总结栏、任务卡片网格、右键菜单占位、浮动添加按钮。
- 已保留 Repository 接口和 mock repository，下一步替换为 Tauri command + Rust SQLite repository。
- 已在 Rust 侧放置 schema 初始化命令占位，后续接入 `rusqlite`。

## 本地命令

```bash
npm install
npm run dev
npm run build
npm run tauri:dev
npm run tauri:build
```

从仓库根目录也可以使用：

```bash
npm run win:dev
npm run win:web:build
npm run win:build
```

