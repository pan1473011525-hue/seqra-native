# 原生滚动边缘模糊修正

删除上一版 SeqraStatusBarBackdrop 和标题栏渐变蒙版。iOS 26 及以上使用 safeAreaBar 注册实际页头，系统 scrollEdgeEffectStyle(.soft) 直接模糊经过页头下方的内容。页头固定、内容在其下滚动；不绘制颜色遮挡条。今日、周期、任务、空间、我的及共用二级页头统一接入。iOS 26 之前使用系统 ultraThinMaterial 兼容，未在旧系统实机验收。

3 项原生 UI 测试通过：重点横滑与任务访问；深浅主题滚动；勾选、切换页面及二级设置导航。截图来自隔离模拟器的演示数据。手机上的独立“序格测试”已覆盖安装、启动成功，保留数据。

官方接口说明：[safeAreaBar](https://developer.apple.com/documentation/swiftui/view/safeareabar(edge:alignment:spacing:content:))、[ScrollEdgeEffectStyle](https://developer.apple.com/documentation/swiftui/scrolledgeeffectstyle)。
