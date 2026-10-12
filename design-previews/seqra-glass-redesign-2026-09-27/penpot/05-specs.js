const S=storage.seq;
S.spec=S.board(null,'05 · 规范 / 范围与动效',0,896,1248,1112,'paper',18);S.spec.showInViewMode=false;const b=S.spec;
S.text(b,'Heading','Seqra Mac · Glass UI',32,928,1120,'pageTitle');S.text(b,'Subtitle','米纸暖白 / 陶土橙 / 思源黑体',32,974,1120,'body','secondary');
S.text(b,'Scope title','本轮边界',32,1024,420,'section');
S.text(b,'Scope','今日页、任务卡、侧边栏和相关控件采用新材质。\n空间内画布的外观完整保留，不应用这套新样式。\n保留现有日期导航、继承重点及设置 / 回收站入口。',32,1060,1130,'body','ink',80);
S.text(b,'Typography heading','排版 · 留白来自布局，不来自放大文字',32,1174,1120,'section');
Object.entries(S.type).forEach(([key,[size,line,weight]],i)=>{const x=32+(i%4)*296,y=1220+Math.floor(i/4)*84;S.text(b,'Type / '+key,'序格 · '+size+' px',x,y,276,key);S.text(b,'Type spec / '+key,key+'   '+size+' / '+line+'   '+weight,x,y+36,276,'caption','muted');});
S.text(b,'Palette heading','颜色变量',32,1418,480,'section');
['paper','surface','sidebar','ink','secondary','orange','accentSoft','border'].forEach((color,i)=>{const x=32+i*148;const sw=S.rect(b,'Color / '+color,x,1460,128,48,color,8);S.stroke(sw,'border',.6);S.text(b,'Color label / '+color,color,x,1520,140,'meta');S.text(b,'Hex / '+color,S.c[color],x,1542,140,'caption','muted');});
S.text(b,'Motion heading','翻卡与阅读焦点',32,1602,1000,'section');
S.text(b,'Motion specification','打开 · 420 ms：源卡片向整个窗口中心移动，轻微前移；绕 Y 轴翻转 180°，展开至 720 × 400。\n背景 · 同步虚化至 28 px，叠加暖白遮罩；背景文字应完全不可读。\n关闭 · 沿原路径收回；返回后恢复原始列表位置和键盘焦点。\n减少动态效果 · 改为约 160 ms 淡入淡出，避免三维运动。',32,1644,1168,'body','ink',110);
S.text(b,'Scrolling heading','长内容与滚动条',32,1800,1040,'section');
S.text(b,'Scrolling specification','子任务和备注独立上下滚动；卡片头部、操作区固定，整体尺寸不随内容增长。\n静止与悬停：滚动条隐藏。实际滚动：显示 3 px 滑块；停止约 2 秒后淡出。\nPenpot 原型演示打开 / 翻回的页面切换；3D 翻面、真实独立滚动与滚动条时机属于 Mac 实现规范。',32,1840,1168,'body','secondary',92);
S.text(b,'Prototype note','上方三张画板依次为：今日默认、详情静止、详情滚动中示意。',32,1960,1150,'meta','muted');
// Small captions outside screens keep implementation explanations out of product UI.
[['默认 · 点击首张任务卡查看详情',0],['详情 · 整个窗口居中，背景不可读',1344],['滚动中示意 · 滑块只在滚动时短暂出现',2688]].forEach(([t,x])=>S.text(null,'Review caption',t,x,788,1248,'body','secondary'));
penpot.selection=[];penpot.viewport.zoomIntoView([S.main]);
return {spec:b.id,main:S.main.id,detail:S.detail.id,scroll:S.scroll.id,components:S.componentsBoard.id};
