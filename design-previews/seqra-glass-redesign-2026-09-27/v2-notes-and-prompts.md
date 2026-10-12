# V2：正常桌面字号与卡片翻面

后续更新：V2 原位翻转及缩小尺寸方案已被用户修正，以 `v3-centered-card.md` 的窗口中心展示、首次展开尺寸和独立滚动规则为准。下文保留为历史设计记录。

交付图片：`03-v2-card-front.png`（默认正面）、`04-v2-card-back-focus.png`（背面前景与背景虚化）。生图已目视检查。实际生图中卡片位置与放大比例为近似表达；实现时需要以原卡片中心作变换，并验证真实翻转动画的连贯性。当前未修改应用代码。

## 翻面卡片尺寸二次修正

对前景卡片整体等比缩小至 85%，原提示词指定中心 x=615、y=433；其余背景保持不变。本次历史修正已由 V3 规则取代。

## 翻面后状态完整提示词

Use case: ui-mockup edit.
Use the attached image as an EXACT composition reference. Render a single later interaction frame of THIS SAME Seqra Mac UI: the FIRST (left) task card has been clicked and turned over about its vertical axis to reveal its detailed BACK face. This is the settled final frame after a 180-degree flip, with the back face front-facing and readable. Static screenshot, no arrows illustrating motion.
Preserve the app, window, sidebar, list, wallpaper, warm rice-paper and terracotta palette, and positions of all unselected elements. The sidebar is still heavy 90% opaque frosted glass as reference.
Selected card behavior: original left card bounding box approx x320–909 y304–560 in this 1586x992 reference. Turn that SAME card over, gently advance it toward the viewer, scale it only 1.12x about its ORIGINAL CENTER. Final bounds roughly x285–944 and y285–580, width 659px height295px. Keep LANDSCAPE shape, rounded corners same visual family. The card must stay near its original left-hand position, NOT become a central modal, NOT shift to right inspector, NOT become a tall portrait sheet. Do not leave a visible second front card under it. It is one physical two-sided card, not an overlay dialog opening from elsewhere. Soft wider contact shadow below suggests gentle Z-axis elevation, bright fine rim, near-opaque ivory frosted glass body so sharp text readable.
GLOBAL DEFOCUS: everything except this ONE flipped task card is softly but clearly out of focus with approximately 6px gaussian optical blur, and slightly muted contrast. This includes other task card, list, all page heading/date/toolbar and the sidebar. The window outline can stay defined. Recognizable app layout remains, not erased or blanked, not black dimmed. Selected card is perfectly sharp, visually forward. No excessive bloom or glow.
BACK FACE layout compact native desktop type: all body text about 13px at image scale, title 18px semibold, metadata12px. Important: SMALL refined desktop font, not large accessibility font. Do not use large titles or large CTA.
Top left same task title '完成新一轮界面设计', tiny '进行中' terracotta capsule beside. Top right a small curved flip-back icon and '翻回' label, not a dialog close X.
Second line small '工作 / 设计' and '9月29日截止', separator, '高优先级'. Fine divider.
Middle uses two purposeful compact columns: left titled '子任务 2 / 3', three rows with small check circles: checked '确定配色与材质', checked '整理交互方向', unchecked '确认界面预览'. Right titled '备注', two short 13px lines '减少首屏字段，保留操作入口。' and '重点打磨翻面与背景虚化。'. Keep aligned, refined and readable.
Footer a fine divider then tiny '编辑任务' text action at left, a modest 28px high warm terracotta glass button '标记完成' at right. No huge full-width CTA, no huge empty areas inside back face. A small native black cursor sits near '翻回'.
Do not change the original app navigation, task names or logo. Do not add extra panels or cards. All background content remains the SAME reference, only intentionally blurred. Core visual communication: the original small landscape task card has flipped to its detailed reverse and moved gently forward while the whole rest of the interface recedes into soft focus. One polished actual desktop screenshot, no captions outside app, no instructional diagram, no device mockup.

依据用户反馈：留白通过布局与间距形成，不用大字号撑开。侧栏改为更不透明的毛玻璃。详情从同一张卡片翻面进入，轻微放大并向前抬升，其余界面虚化。

设计目标（逻辑尺寸，并非生图像素级保证）：正文及导航 13px、辅助信息 11–12px、卡片标题 16px、页面标题 23px。翻面建议 400–450ms，完成后卡片正对用户；放大约 1.10–1.12 倍，背景模糊约 6px，同时轻微降低对比度。再次翻回或按 Esc 恢复。两张预览仅为静态状态，尚未实现动效。

## 默认状态完整提示词

桌面尺寸二次修正提示词：

undefined

初始生成提示词：

Use case: ui-mockup.
Redesign the attached Seqra desktop UI screenshot following the user's critical feedback. Generate ONE polished straight-on macOS productivity app screenshot. Landscape 16:10. This is a NEW V2 replacing the oversized typography in the reference, not a recolor.
MOST IMPORTANT: NORMAL SMALL DESKTOP TYPE. Treat the full image as a 1440 by 900 logical pixel Mac display. Sidebar and body text 13px, secondary metadata 11px, task titles 16px semibold, section titles 14px semibold, page heading '今日' only 23px. Header/date 12px. No giant bold titles. Nothing above 24px. The previous reference is badly oversized: make all type about HALF its previous relative size. Layout and spacing provide breathing room, not large lettering. Native desktop density like a refined Mac productivity app at 100% zoom. No marketing slogan below the page heading.
Preserve the existing rice paper / terracotta palette: #FBF7F2, #FFFDFA, #D9794F, readable warm charcoal. App occupies 97% of image, small outer margins, fine macOS window border and 18px radius. Barely visible calm sand desktop outside, not dominant wallpaper.
Left sidebar exactly 190 logical pixels wide, HEAVIER MORE OPAQUE frosted glass: 90% milky ivory opacity, strong fine blur, only vague diffuse warm light through it, no visible sand contours or clear wallpaper through sidebar. Slim white rim, gentle gray edge. Sidebar compact small 24px real Seqra icon from image2 near '序格', modest 14px brand; macOS traffic lights above. Small 15px thin line icons and 13px labels in 34px-high navigation rows '今日', '周期', '任务', '空间', '数据'; 今日 selected in soft terracotta glass pill. Beneath a deliberate gap: '我的空间', '工作', '生活'. Bottom small settings and sync indicators. NO huge icons or giant nav spacing.
Workspace: 32px left/right padding. Top title '今日' (23px only), date '9月27日 周日' beside it in 12px; right small 30px-high glass search field '搜索任务' and small rounded orange glass '+ 新建任务' button, not a giant pill.
Beneath title, a quiet thin 48px tall week strip 21 to 27 with tiny weekdays, 27 selected using subtle warm glass capsule. Under it a small section label '今日重点' and small '2 项'.
Two SIDE BY SIDE equal LANDSCAPE task cards, each about 510 logical px wide by 270px high, 18px corner radius. Their width to height ratio must be about 1.9:1. These are physical two-sided cards that will turn over to show details in the next image. This image shows their FRONTS. Strong composition, careful proportional spacing, more visual room around SMALL text. No huge type filling the cards.
First card on LEFT: soft milky warm glass subtle top rim and diffuse shadow, small amber dot + '进行中' top-left, tiny ellipsis top-right. 16px title '完成新一轮界面设计', one short 12px line '先确定方向，再打磨细节'. Much lower visual emphasis on secondary information. Lower area slim 2px orange progress rule, tiny '2 / 3', '工作 / 设计', '9月29日'. At lower right tiny flip-style rounded arrow icon + '查看详情' in 11px. No giant CTA, no standalone inspector. Card holds concise information only and uses balanced padding, not a huge title or decorative picture.
Second card same size on RIGHT: small muted state '待开始', 16px title '准备下周计划', short line '确认重点与时间安排', tiny metadata '工作 / 规划', '9月28日', a delicate circular checkbox; same small '查看详情' flip icon. No illustration.
Below cards with 28px gap: small label '接下来', tiny '查看全部'. ONE restrained rounded lightly frosted list container with FOUR rows 44px high, 13px text, fine separator lines, small 16px check circles: '整理参考资料', '确认沟通提纲', '归档本周文件', '整理下周素材'. Small muted category aligned middle and date on right. Final small collapsed '已完成 2 项'. Balanced bottom margin. Do not fill space with typography. Both cards remain dominant by surface, spacing and light, not font size.
Glass buttons use subtle translucency, fine highlights, gentle shadows and 8px radii, not rubber or inflated surfaces. This must feel elegant, refined, compact but comfortable, no aged accessibility enlargement. All Chinese legible and tasteful. No giant typography anywhere. No giant date. No external explanation labels, no device mockup, no perspective photograph, no design board. One actual-looking crisp desktop app UI.
