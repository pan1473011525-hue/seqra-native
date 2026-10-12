const S=storage.seq;
S.main=S.board(null,'01 · 今日 / 默认',0,0,1248,760,'paper',22);
S.main.showInViewMode=true;
const m=S.main;
S.bg=S.board(m,'应用界面 · 翻卡时整体虚化',0,0,1248,760);
const b=S.bg;
const wash=S.rect(b,'米纸底色',200,0,1048,760,'surface');S.grad(wash,'white','paper',.94,1);
S.side=S.board(b,'Sidebar / 高不透明毛玻璃',0,0,200,760,'sidebar',0,.94);S.side.backgroundBlur={value:24};
S.rect(S.side,'Sidebar hairline',199,0,1,760,'border',0,.7);
['#F16A60','#EDBF53','#65B779'].forEach((c,i)=>S.ellipse(S.side,'Window control '+i,20+i*20,18,12,c));
S.text(S.side,'Brand','序格  Seqra',62,67,128,'cardTitle');
// Real application mark is imported separately and placed at (24, 62).
S.navItems=[];
[['今日','sun'],['周期','calendar-days'],['任务','list-checks'],['数据','chart-bar']].forEach(([label,icon],i)=>{
 const n=S.board(S.side,'Navigation / '+label,12,132+i*44,176,36,i===0?'accentSoft':null,12);S.icon(n,icon,28,141+i*44,18,i===0?'orange':'ink');S.text(n,'Label',label,62,140+i*44,106,'bodyStrong',i===0?'accentText':'ink');S.navItems.push(n);
});
S.rect(S.side,'Section divider',20,324,160,1,'border',0,.8);
S.spaces=S.board(S.side,'我的空间 · 总览入口',20,344,160,28);S.text(S.spaces,'Section label','我的空间',24,347,112,'meta','secondary');S.icon(S.spaces,'plus',163,349,16,'secondary');
[['工作','folder'],['生活','house']].forEach(([label,icon],i)=>{const row=S.board(S.side,'Space / '+label,12,386+i*44,176,36);S.icon(row,icon,28,395+i*44,18,'ink');S.text(row,'Space name',label,62,394+i*44,100,'body');});
S.sideFooter=S.board(S.side,'Sidebar footer',16,700,168,32);S.flex(S.sideFooter,'row',8);
S.settings=S.button(S.sideFooter,'Button / 设置','设置',16,700,80,'secondary','settings');S.trash=S.button(S.sideFooter,'Button / 回收站','回收站',104,700,80,'secondary','trash-2');
// Footer labels need compact 12 px to preserve equal, useful touch targets.
for(const btn of [S.settings,S.trash]){const label=btn.children.find(c=>c.name==='Label');label.applyTypography(S.styles.meta);label.x=btn.x+33;label.resize(44,18);label.y=btn.y+7;const ico=btn.children.find(c=>c.name.startsWith('Icon'));ico.x=btn.x+10;}
S.text(b,'Page title','今日',232,32,200,'pageTitle');
const search=S.board(b,'Search task',890,28,182,32,'white',8,.55);S.stroke(search,'border',.55);S.icon(search,'search',902,36,16);S.text(search,'Placeholder','搜索任务',928,34,126,'body','muted');
S.newTask=S.button(b,'Button / 新建任务','新建任务',1088,28,128,'primary','plus');
S.text(b,'Section / 今日重点','今日重点',232,108,108,'section');S.text(b,'Count','2 项',312,110,50,'meta','muted');
S.date=S.board(b,'Date navigation / 保留现有组件',536,100,432,36);
S.button(S.date,'Previous date','',536,102,32,'secondary','chevron-left').children.find(s=>s.name.startsWith('Icon')).x=544;
S.icon(S.date,'calendar',591,110,16);S.text(S.date,'Date label','9月27日 · 周日 · 农历八月十七',619,108,292,'section','secondary');
S.button(S.date,'Next date','',936,102,32,'secondary','chevron-right').children.find(s=>s.name.startsWith('Icon')).x=944;
S.inherit=S.button(b,'Button / 继承重点','继承重点',1104,102,112,'secondary','calendar-sync');
S.front=(p,name,title,note,x,y,active=true)=>{
 const card=S.board(p,name,x,y,480,216,'white',18,.72);card.backgroundBlur={value:16};S.stroke(card,'white',.95);S.shadow(card);
 if(active){const haze=S.ellipse(card,'暖橙透光',x+262,y+59,262,'accentSoft',.27);haze.blur={value:28};}
 S.chip(card,active?'进行中':'待开始',x+20,y+18,active);S.icon(card,'more-horizontal',x+438,y+22,18);
 S.text(card,'Task title',title,x+24,y+62,422,'cardTitle');
 S.text(card,'Task summary',note,x+24,y+94,422,'body','secondary');
 if(active){S.rect(card,'Progress track',x+24,y+132,276,4,'hairline',2);S.rect(card,'Progress value',x+24,y+132,69,4,'orange',2);S.text(card,'Progress count','2 / 8',x+24,y+144,80,'meta','secondary');}
 else S.check(card,'Task completion',x+436,y+66);
 S.icon(card,'folder',x+24,y+184,16);S.text(card,'Project','工作 / '+(active?'设计':'规划'),x+49,y+182,120,'meta','secondary');S.icon(card,'calendar',x+167,y+184,16);S.text(card,'Due date',active?'9月29日':'9月28日',x+192,y+182,96,'meta','secondary');
 const detail=S.board(card,'Action / 查看详情',x+346,y+174,114,30,'accentSoft',12,.8);S.text(detail,'Label','查看详情',x+359,y+180,74,'meta','accentText');S.icon(detail,'chevron-right',x+437,y+182,14,'orange');
 return card;
};
S.card1=S.front(b,'Task front / 界面设计','完成新一轮界面设计','先确定方向，再打磨细节。',232,160,true);
S.card2=S.front(b,'Task front / 下周计划','准备下周计划','确认重点与时间安排。',736,160,false);
S.text(b,'Section / 接下来','接下来',232,414,140,'section');S.text(b,'View all','查看全部',1128,416,68,'meta','secondary');S.icon(b,'chevron-right',1200,419,14);
S.list=S.board(b,'Task list / 接下来',232,452,984,224,'white',18,.72);S.stroke(S.list,'white',.95);S.shadow(S.list,24,8,.025);S.list.backgroundBlur={value:16};
S.rows=[];
[['整理参考资料','工作 / 设计','9月27日'],['确认沟通提纲','工作 / 沟通','9月27日'],['归档本周文件','生活 / 整理','9月28日'],['整理下周素材','工作 / 规划','9月29日']].forEach(([title,project,date],i)=>{
 const y=460+i*42;const r=S.board(S.list,'Task row / '+title,252,y,944,42);S.check(r,'Task completion',252,y+10);S.text(r,'Task title',title,292,y+10,336,'bodyStrong');S.icon(r,'folder',652,y+12,16);S.text(r,'Project',project,680,y+11,208,'meta','secondary');const t=S.text(r,'Due date',date,1094,y+11,82,'meta','secondary');t.align='right';S.rect(r,'Row divider',292,y+41,884,1,'hairline',0,.8);S.rows.push(r);
});
S.icon(S.list,'chevron-down',254,646,16);S.text(S.list,'Completed collapsed','已完成 2 项',286,643,180,'meta','secondary');
S.main.setPluginData('seqra-scope','Space canvas appearance is excluded and remains unchanged.');
penpot.viewport.zoomIntoView([m]);
return {main:m.id,children:penpotUtils.findShapes(()=>true,m).length};
