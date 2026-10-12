const F=storage.full;
for(const [idx,key,title,range,cols] of [[0,'cycle-week','周期 / 周视图','9月28日 — 10月4日',['周一 28','周二 29','周三 30','周四 1','周五 2','周六 3','周日 4']],[1,'cycle-month','周期 / 月视图','2026年9月',['第1周','第2周','第3周','第4周','第5周']],[2,'cycle-quarter','周期 / 季度视图','2026年第四季度',['10月上','10月下','11月上','11月下','12月上','12月下']]]){
 const b=F.new(key,title,'周期','时间轴沿用现有周、月、季度能力；任务详情统一向窗口中心展开。');F.period(b,['周','月','季度'],idx,range);
 F.segment(b,['全部','未完成','已完成'],1,232,152,222);F.tag(b,'跨期未完成 2',470,156,'accentText','accentSoft',122);F.button(b,'显示全部日期',1092,153,124,'ghost');
 const p=F.panel(b,'Gantt timeline',232,214,984,460);F.text(p,'Task column','任务',22,18,225,'meta','secondary');const cw=700/cols.length;
 cols.forEach((v,i)=>{F.text(p,'Column / '+v,v,268+i*cw,18,cw,'meta','secondary').align='center';F.rect(p,'Grid',268+i*cw,62,1,356,'hairline',0,.65);});F.rule(p,20,58,944);
 const names=['完成新一轮界面设计','整理交互反馈','准备项目演示','更新帮助文档','归档参考素材'];
 names.forEach((v,i)=>{const y=82+i*65;F.text(p,'Task title',v,22,y,230,'bodyStrong');F.text(p,'Project','工作 / '+(i<3?'设计':'整理'),22,y+24,220,'caption','muted');let start=[0,.6,1.5,2.2,3.4][i]*700/7,ww=[2.6,2.3,3.7,2.8,2.1][i]*700/7;const bar=F.board(p,'Timeline / '+v,268+start,y+2,ww,30,i===0?'accentSoft':i===4?'greenSoft':'sidebar',12,.8);F.text(bar,'Date or progress',i===4?'已完成':i===0?'2 / 8 · 推进中':'待开始',12,5,ww-24,'meta',i===4?'green':i===0?'accentText':'secondary');F.links.push({id:bar.id,target:'detail'});});
 F.rect(p,'Today line',idx===0?318:idx===1?910:312,60,1,358,'orange',0,.45);F.text(b,'Timeline footnote','拖动时间范围查看任务安排 · 点击任务查看详情',252,698,650,'meta','muted');
}
{
 const b=F.new('tasks','任务 / 分组清单','任务','保留逾期、待开始、规划中、推进中、已完成分组与任务筛选。');F.segment(b,['全部任务','待安排','长期未更新','待确认完成'],0,232,104,486);F.button(b,'筛选',1112,105,104,'secondary','list-checks','task-filter');
 const groups=[['逾期',1,179,[['确认项目交付清单','工作 / 沟通','9月26日']]],['待开始',2,291,[['准备项目演示','工作 / 规划','10月2日'],['归档参考素材','生活 / 整理','未安排']]],['规划中',1,460,[['梳理下周的工作安排','工作 / 规划','10月4日']]],['推进中',1,572,[['完成新一轮界面设计','工作 / 设计','9月30日']]]];
 groups.forEach(([t,n,y,rows])=>{F.text(b,'Group / '+t,t,240,y,220,'section',t==='逾期'?'danger':'ink');F.text(b,'Count',String(n),330,y,60,'meta','muted');rows.forEach((v,i)=>F.taskrow(b,v[0],y+32+i*49,v[1],v[2],null,968,240));});F.text(b,'Completed collapsed','⌄   已完成  8',240,697,270,'body','secondary');
}
{
 const b=F.new('task-filter','任务 / 筛选与待确认','任务','筛选保留现有维护入口：待安排、长期未更新、待确认完成。');F.segment(b,['全部任务','待安排','长期未更新','待确认完成'],3,232,104,486);F.text(b,'Filter hint','子任务已完成，主任务还未标记完成',240,166,760,'body','secondary');F.taskrow(b,'准备项目演示',211,'工作 / 规划','10月2日',null,968,240);F.taskrow(b,'整理素材归档',261,'生活 / 整理','9月30日',null,968,240);
 const p=F.panel(b,'Filter menu',912,153,304,240);['全部任务','待安排','长期未更新','待确认完成'].forEach((t,i)=>{const r=F.board(p,'Filter option',10,12+i*51,284,44,i===3?'accentSoft':null,12);F.text(r,'Label',t,14,0,230,'body',i===3?'accentText':'ink',44);if(i===3)F.icon(r,'check',254,14,16,'accentText');});F.text(b,'Filter note','长期未更新：主任务与子任务已超过 14 天未更新',240,686,790,'meta','muted');
}
{
 const b=F.new('spaces','我的空间 / 项目总览','我的空间','从我的空间标题进入；侧栏只保留标题与项目，不新增空间按钮。');F.text(b,'Subtitle','把相关的事情，放在一起。',232,100,700,'body','secondary');F.button(b,'新建空间',1100,98,116,'secondary','plus','create-space');
 [['工作','设计、协作与日常推进','12 项任务 · 3 个分支',.64,'briefcase'],['生活','给日常留一点从容','5 项任务 · 2 个分支',.4,'house']].forEach((a,i)=>{const p=F.panel(b,'Space card / '+a[0],232+i*506,170,478,262);F.icon(p,a[4],28,28,25,i?'green':'accentText');F.button(p,'',416,22,32,'ghost','more-horizontal','edit-space');F.text(p,'Space name',a[0],28,81,350,'detailTitle');F.text(p,'Description',a[1],28,125,380,'body','secondary');F.text(p,'Task count',a[2],28,179,380,'meta','muted');F.rect(p,'Progress track',28,224,422,3,'hairline',2);F.rect(p,'Progress',28,224,422*a[3],3,i?'green':'orange',2);F.links.push({id:p.id,target:'space-list'});});
 F.text(b,'Unclassified section','暂不分类',240,482,300,'section');F.taskrow(b,'阅读并整理参考资料',523,'暂不分类','未安排',null,968,240);F.taskrow(b,'记录一个新的想法',576,'暂不分类','未安排',null,968,240);
}
{
 const b=F.new('space-list','工作 / 列表视图','工作','仅重构空间列表；画布模式完整保留现有外观。');F.text(b,'Space description','设计、协作与日常推进',232,101,600,'body','secondary');F.segment(b,['画布','列表'],1,820,97,150);F.links.push({id:penpotUtils.findShape(s=>s.name==='Option / 画布',b).id,target:'canvas-reference'});F.button(b,'新建分支',987,98,112,'secondary','plus','branch');F.button(b,'空间设置',1108,98,108,'ghost','settings','edit-space');
 [['设计',180,['完成新一轮界面设计','整理交互反馈']],['规划',366,['准备项目演示','梳理下周的工作安排']],['未分配分支',552,['整理项目参考资料']]].forEach(([t,y,ts])=>{F.text(b,'Branch / '+t,'⌄   '+t,240,y,500,'section');F.button(b,'添加任务',1000,y-5,112,'ghost','plus','branch-add');F.button(b,'',1156,y-5,36,'ghost','more-horizontal','branch');ts.forEach((v,i)=>F.taskrow(b,v,y+39+i*49,'工作 / '+t,i?'未安排':'9月30日',null,968,240));});
}
return F.records;
