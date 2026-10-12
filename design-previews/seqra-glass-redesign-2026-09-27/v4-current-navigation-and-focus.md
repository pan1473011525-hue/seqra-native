# V4：遵循现版导航与日期组件，增强背景退焦

交付：`06-v4-current-navigation.png`（默认界面）及 `07-v4-centered-card-strong-blur.png`（居中翻面详情）。已目视核对侧栏无独立空间按钮、我的空间及加号、底部设置与回收站、紧凑日期与继承重点按钮，以及翻面后背景文字不可读。图中布局位置为生成式预览近似值。

根据用户最新确认调整预览，不修改应用代码。

- 一级导航仅今日、周期、任务、数据；我的空间标题兼作空间总览入口，保留右侧加号及下方项目。
- 底部保留并排的设置、回收站，不显示已同步。
- 取消整周日期条，保留现版紧凑日期导航及继承重点按钮。
- 居中翻面卡片延续用户认可的较大尺寸；背景虚化必须达到文字不可辨认，只留下色块和轮廓。
- 保持子任务、备注独立滚动；标题与底部操作固定，滚动条仅实际滚动时显示。

现版核对来源：`native-mac/Seqra/SeqraSidebarView.swift`、`native-mac/Seqra/TodayPage.swift`、`native-mac/Seqra/SeqraComponents.swift`。现有 PeriodNavigationControl 提供前后切日和点击日期回到今天；本预览保留该外观，不将任意日期弹出选择器误报为已存在或已实现。

## 默认界面完整提示词

Use case: ui-mockup edit.
Edit this EXACT Seqra warm rice-paper Mac UI preview, preserving its two front task cards, small desktop typography, 90% opaque milky frosted sidebar, orange accents, existing window, search/New Task controls and task list. Make ONLY these product-structure corrections requested by user. Final one straight-on desktop screenshot same aspect ratio.
1. Sidebar primary navigation must be EXACTLY FOUR entries in this order: '今日', '周期', '任务', '数据'. REMOVE the standalone '空间' navigation item and its four-square icon entirely. Move 数据 upward into the vacated row. Keep selected 今日 peach pill. Below these retain '我的空间' section heading with small '+' action at its right, then project rows '工作' and '生活'. '我的空间' itself is the space overview entry. No second separate space button anywhere.
2. At the BOTTOM of the sidebar, remove the cloud icon, green sync check and all '已同步' status. Replace the two vertically stacked rows with two SMALL EQUAL-WIDTH SIDE-BY-SIDE bottom controls in ONE ROW: thin gear icon + '设置' on left, thin trash icon + '回收站' on right. Preserve bottom inset, subtle frosted glass pill styling, compact 12px type. No sync status or account row.
3. Remove the ENTIRE LARGE SEVEN-DAY STRIP (21 22 23 24 25 26 27) and its broad rounded panel. Restore the current product's compact date navigation. Topmost row remains '今日' at left, search and '+ 新建任务' on right; remove the redundant date beside 今日 so date only appears in date control.
Below topbar place small section title '今日重点' with small '2 项' on left, and a compact subdued glass action with calendar-sync icon and exact text '继承重点' aligned to the FAR RIGHT of this section heading. This button is important and MUST be visible.
Under that section heading place a compact horizontally CENTERED current-style date control: a SMALL previous-day rounded-square button with left chevron, then a small calendar icon with text '9月27日 · 周日 · 农历八月十七', then a SMALL next-day rounded-square button with right chevron. Whole date group only about 430px wide and 32px high in this 1586px wide image. Date text 13px, arrow buttons about 28px. No large weekday strip, no 7 date chips, no full-width date container, no giant arrows. The central date remains a click target of existing period navigation, no open popup in this static view.
REMOVE the old pair of large carousel arrows at upper right near task cards, since they are no longer needed in this two-card preview. Keep only small arrows immediately flanking the compact date.
Below the date row retain the SAME two task FRONT cards side by side, same content and restrained type, title '完成新一轮界面设计' and '准备下周计划'. Do NOT enlarge card typography. Preserve lower '接下来' list of 4 tasks and collapsed '已完成 2 项'. Adjust vertical placement minimally for compact date header, do not add empty giant padding.
Refined compact Mac interface, retain established appearance. All Chinese accurate. No new widgets, no screenshot captions, no changing to a different app. This is normal IDLE browsing state; the interface is sharp and readable.

## 翻面强虚化完整提示词

Use case: ui-mockup edit.
Edit this exact centered task-back Seqra screenshot. Keep the ENTIRE sharp FOREGROUND detail card exactly the same approved large size, Chinese text sizes, two independent scrolling columns, title/status, dates, notes, subtask checkboxes, '翻回', footer '编辑任务' and '标记完成'. Keep it horizontally and vertically centered in the whole software window, including sidebar in center calculation. It is the settled back face after card flip. Sidebar milky opaque, rice-paper/terracotta scheme. Card roughly 800px wide, 430px high in 1584x993 screenshot. No shrinking card and no enlarging fonts.
PRIMARY CORRECTION: the entire interface behind this card is still readable in reference. Make it MUCH MORE HEAVILY BLURRED until absolutely NO background word or letter is legible. Think true Gaussian blur radius 24–32 logical pixels at this size, roughly 4–5 TIMES the blur of the reference, plus a faint 12% milky overlay to lower contrast. All sidebars, main heading, toolbar, dates, task-card titles and list text behind the foreground must dissolve into SOFT DIFFUSE COLOR AND SHAPE ONLY. At 100% view none of those words should be decipherable. Do NOT redraw crisp text over blur. Keep the selected centered card perfectly sharp with a clean crisp edge and soft lifted shadow. Blur ends cleanly outside its silhouette. No blur on any foreground text, no gaussian glow over the card. Background is muted creamy shapes, not a blank white sheet, and not dark black dimming.
Background layout must reflect the corrected current product structure, although content is unreadable due to blur:
- Left nav only 4 soft icon/text rows for 今日, 周期, 任务, 数据. NO separate 空间 row.
- Below a 我的空间 heading area and two project entries.
- Bottom sidebar a SINGLE horizontal pair of settings and trash actions, NO sync cloud or green dot.
- No large seven-day date strip. Main top has compact title/search/new-task, then focus heading with inherit-focus action at far right; beneath it only a small centered previous/date/next group, about 430px wide and 32px high.
- Two front task cards and lower task list as diffuse background shapes. Do not duplicate the foreground card's subtask content behind it; background source card remains a faint normal front-task card shape.
Foreground independent notes/subtask columns are in IDLE state, scrollbar thumbs and tracks fully HIDDEN. The bottom fades suggesting overflow remain subtle as in reference. Fixed title and footer don't scroll.
Maintain the approved original large detail card. Absolutely strong background defocus is the key. This is a SINGLE beautiful static finished screenshot, no captions, no visible blur explanatory text, no arrows or new side panels.
