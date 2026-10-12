# V3：窗口中心翻面详情

预览文件：`05-v3-centered-card-scroll-idle.png`。已目视检查居中展示、长内容分栏、静止时隐藏滚动条及背景虚化。生成图只近似表达中心和尺寸，实现时按窗口坐标精确计算。

本版规则取代 V2 的原位翻转及缩小卡片方案。基于用户最新确认：

- 无论源卡片在哪里，翻转时均平移到整个软件窗口的中心（包含侧栏计算），同时向前抬升；翻回时返回源卡片位置。
- 详情大小以第一次翻面稿为准：约 768 × 384 图片像素，约占原预览窗口宽度的一半；实际实现需换算逻辑尺寸并适配小窗口。
- 标题、元信息、子任务和备注分栏标题、底部操作固定。
- 子任务与备注各自独立上下滚动，内容增多不撑高卡片。
- 滚动条仅在对应区域实际滚动时显示；静止和仅悬停不显示。停止后淡出。滚动条以覆盖式显示，不挤占内容宽度。
- 其余界面虚化，侧栏继续使用较不透明毛玻璃。此图展示停止滚动后的状态，因此不出现滚动条。

静态概念图，不代表动画、滚动或滚动条显隐行为已经实现。

## 内置 imagegen 完整提示词

Use case: ui-mockup edit.
Update this exact Seqra Mac UI concept according to the user's approved interaction specification. Keep the SAME overall screenshot, warm rice-paper color palette, strongly blurred background interface, heavy opaque frosted sidebar and sharp milky foreground card. Make these specific revisions:
1. CENTER THE EXPANDED CARD IN THE WHOLE SOFTWARE WINDOW. The app window outer bounds in the image are about x44..1542, y39..951. Its center is x793,y495. Move the sharp foreground detail card to that exact whole-window center, including the sidebar when calculating center. DO NOT center it only in the right content area. Do not keep it near its source card. Any source task card will flip and translate to this common centered location.
2. KEEP THE ORIGINAL LARGE CARD SIZE of this reference. It is about 768px wide and 384px high in a roughly 1586x992 image. Keep that width and height, not a tiny compact variant and not larger. Target outer bounds approximately x409..1177,y303..687. Preserve its landscape 2:1 ratio and rounded glass form. Preserve the reference's regular desktop font sizes and refine body text to compact readable 14–15px if needed; do not enlarge text.
3. Card header and footer remain FIXED. Header same title '完成新一轮界面设计', same small '进行中', small flip-back icon and '翻回'. Metadata '工作 / 设计', '9月29日截止', '高优先级'. Footer '编辑任务' and small terracotta '标记完成' button. No giant full width button.
4. The card middle has TWO INDEPENDENT vertically SCROLLABLE content viewports. Left column subtask list, right column notes. Both scroll INSIDE the fixed-height card, not the entire card or whole app. Their headings stay fixed at top of each column. Tiny central vertical separator. Show enough content to make overflow credible without expanding the card.
Left title '子任务 2 / 8'; visible rows checked '确定配色与材质', checked '整理交互方向', unchecked '确认界面预览', then the top portion of the next row '补充交互细节' gently clipped/faded at the lower boundary of the list viewport. Additional rows exist off-screen, no invented long list beyond the viewport.
Right title '备注'; multiple compact lines of a natural Chinese note: '减少首屏字段，保留操作入口。' '重点打磨卡片翻面与背景虚化。' '详情统一在窗口中心展开。' '长内容在卡片内部独立滚动。' and a little next text fading at bottom to suggest more. Keep precise clipped viewport bounds above footer.
5. This is the IDLE / STOPPED SCROLLING frame. ALL SCROLLBARS ARE HIDDEN. No permanent tracks, no vertical gray lines at far right of columns, no scroll arrows. During real interaction an extremely thin overlay scrollbar would appear only in the actively scrolling column and fade after stopping, but in THIS static idle frame do not draw any scrollbar. Use only extremely subtle bottom content fade to indicate overflow, never a large blank gradient.
Everything behind the foreground detail card stays softly blurred as in reference: page headers, left sidebar, underlying cards, task list. A wide soft shadow makes the centered card feel gently advanced toward the viewer. It is the reversed back of the task card, not a separate right-side inspector. Keep the desktop app window and wallpaper position identical, no labels outside the app, no arrows, no diagrams, no additional screens. Sharp Chinese foreground, beautiful restrained glass. One finished screenshot.
