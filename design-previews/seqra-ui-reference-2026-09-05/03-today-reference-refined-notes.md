# Seqra 今日页参考风格重做

2026-09-05。依据用户明确纠正，使用内置 image_gen 以原参考图为视觉母版重做。只生成 UI 概念图，未修改应用代码。

交付：03-today-reference-refined.png，Mac/iPhone 配对，1774×887。具体尺寸以 sips 核验为准。

修改方向：屏内冷暖光晕、乳白半透明面板、细腻彩色图标、降低文字重量和主按钮饱和度。保留今日重点、任务、归属、日期、负责人、优先级、子任务、搜索新建、导航与本地保存状态。顶部摘要为现有任务数据派生表达的设计提案，尚未实现。

图中生成的圆圈选中与完成状态存在外观接近的问题，正式交互稿需明确区分。此轮只评审风格，不视为完整功能或可访问性验收；版本不覆盖前稿。

## 提示词

Use the attached image as a STRICT VISUAL STYLE MASTER, not loose inspiration. Create a Seqra work planner interface with virtually the SAME rendering language, background illumination, translucent surface opacity, compact typography scale, delicate colorful icons and panel hierarchy as this exact reference. The previous attempt failed by turning this into a conventional opaque white SaaS workspace with hard borders and large bold headings. Do not do that.

Image composition: a wide 2:1 landscape 2048x1024 board, Mac interface on left taking 76% width and an iPhone screen on right taking 21%, slim gap. The Mac interface must retain a WIDE 16:10 shape similar to the reference, not tall narrow columns. Both are perfectly front-on, no hardware bezel, no perspective, no drop-shadow device mockup. Their INTERIORS have the reference's luminous multicolor atmosphere. Only very narrow outer margins. All Chinese text crisp at correct UI scale.

STRICT MATERIAL / COLOR MATCH:
Look at reference: inside the app, pale cornflower blue glows through lower left and middle, lavender blooms behind upper-center content, peach light spills through the top right, soft pink washes right lower edge. Broad, flowing, blurred illumination and a few nearly invisible sweeping light arcs inside the app itself. Recreate these luminous areas as a continuous layered backdrop under translucent frosted-white panels. DO NOT put all gradient in the board margins and leave the whole app opaque white.
Panels are semi-transparent milk white approx 55–70% with softly diffused light showing THROUGH; NO visible gray outlines or inset outlines, NO heavy shadows, NO nested bordered row cards, NO stark white blocks. Separation by 12–16px gutters and slightly different translucency. Corners modest 10px. Small active controls have pale blue/lavender tint and blue text, never a hard saturated royal-blue primary rectangle. Fine colored icons in gentle blue green lavender amber with tiny soft dimensional shading like the REFERENCE, not all thin monochrome outlines and not large cartoon objects. Dark navy typography, secondary slate text; page title 24px equivalent, section labels 13–14px, task names 15–16px — NOT giant 40px headline. The whole effect is softly luminous, delicate, harmonized, barely edged, and clearly like the attached reference.

Replace the industrial app CONTENT with real Seqra functionality, preserving similar visual composition:
MAC overall heading top-left '序格 Seqra' with small colored four-tile logo and tiny subline '把今天与接下来的事，安排清楚'. Top right unobtrusive '已同步' and '9月5日 · 星期六', small pale-blue '+ 新建任务' control, search icon. No account avatar/login.
Left sidebar semi-transparent and inset with modest rounded corners, width 145px: '今日' selected, then '周期', '任务', '空间', '数据'. Under small '我的空间' add '内容制作', '品牌运营'. Bottom '回收站' and '设置'. At bottom of sidebar a small luminous status block with mint check icon and '本地数据已保存'.
Across main area TOP shallow summary strip with FOUR small translucent tiles matching source reference's little statistic tiles. These are REAL task-derived summary counts with small delicate colored icons and compact figures: '今日任务  5', '今日重点  2', '已完成  1', '待完成  4'. Do not make these huge KPI hero numbers. Values 22px equivalent.
Under strip, arrange three functional panels: LEFT large panel 62% of area '今日重点' + quiet '管理重点'. TWO spacious unboxed task groups with circles:
'品牌短片分镜' / '内容制作 · 拍摄筹备' / '把开场的三个镜头再理顺。' / '今天截止 · 高优先级 · 子任务 2/4'.
'九月内容排期' / '品牌运营 · 内容规划' / '给采访和剪辑各留半天。' / '9月8日截止 · 中优先级'.
Task groups sit directly on translucent parent panel with thin divider ONLY, no own rectangular background. Selected task marked by a small blue dot next to title, no side stripe.
RIGHT panel 38% '任务详情' shows selected '品牌短片分镜'. Compact 2-column fields '状态 进行中', '负责人 我', '优先级 高', '日期 9月3日—9月5日', '空间 内容制作', '分支 拍摄筹备'. Below '子任务 2/4' with checked '确定开场', checked '整理参考', unchecked '补充分镜', unchecked '确认镜头'. All open rows. Small '编辑任务' and '关联文件夹' text links bottom. Not a chart.
BOTTOM left under focus a wide short translucent panel '今日任务', 3 crisp airy rows: '整理采访提纲' + '进行中'; '确认拍摄场地' + '待开始'; checked '归档上周素材' + '已完成'. A small '+ 添加任务' link. Bottom thin soft footer '已保存到本机 · 刚刚同步'.

IPHONE: preserve SAME interior gradient glow and translucent milk-white surfaces, exact icon language and typography. No thick white device bezel. iOS statusbar and top header '今日', search plus. Date row '9月5日 · 星期六' with prev next icons. One compact translucent horizontal summary strip '任务 5    重点 2    完成 1'. Below one translucent panel '今日重点' and same two unboxed task groups, title/space/note/due priority readable. Then one compact panel '今日任务' same 3 tasks with check circles. Bottom 5 icons+labels '今日 周期 任务 空间 更多' with soft blue selection. The phone does not display a desktop inspector; task tap would open detail. Same stored task data.
No industrial content, factory, equipment, personnel, fake AI or cloud accounts. No 3D illustrations. A design borrowing the REFERENCE's ACTUAL translucent glowing style faithfully, with correct Seqra functions. Do not interpret 'professional' as stark white and dark oversized headings. Surface light and panel translucency fidelity is highest priority.
