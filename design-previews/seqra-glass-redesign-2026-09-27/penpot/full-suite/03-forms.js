const F=storage.full;
for(const edit of [false,true]){
 const {p}=F.modal(edit?'edit-task':'create-task',edit?'编辑任务':'新建任务',680,684);F.field(p,'任务标题',edit?'完成新一轮界面设计':'输入任务名称',28,70,624);F.field(p,'备注',edit?'先确定方向，再打磨细节。':'可选，记录补充信息',28,146,624,72,'area');F.field(p,'空间',edit?'工作':'暂不分类',28,262,296,36,'select');F.field(p,'分支',edit?'设计':'选择空间后可用',356,262,296,36,'select');F.field(p,'状态',edit?'推进中':'待开始',28,344,180,36,'select');F.field(p,'优先级',edit?'高':'中',236,344,180,36,'select');F.field(p,'负责人','我',444,344,208);F.field(p,'开始日期','2026年9月28日',28,426,296,36,'select');F.field(p,'截止日期','2026年9月30日',356,426,296,36,'select');F.text(p,'Color label','卡片颜色',28,512,300,'meta','secondary');['#D9794F','#739AAA','#3D7467','#A78DAA','#C6A765','#DDD6CD'].forEach((c,i)=>{const z=F.rect(p,'Color swatch',28+i*38,545,24,24,c,12);if(i===0)F.outline(z,'accentText',1);});F.rule(p,28,606,624);F.button(p,'取消',442,629,90,'secondary',null,edit?'detail':'today');F.button(p,edit?'保存修改':'创建任务',548,629,104,'primary',null,edit?'detail':'today');
 for(const [label,target] of [['空间','create-space'],['分支','branch'],['开始日期','date-picker'],['截止日期','date-picker'],['状态','selectors'],['优先级','selectors']]){const s=penpotUtils.findShape(s=>s.name==='Field / '+label,p);F.links.push({id:s.id,target});}
}
{
 const {p}=F.modal('edit-subtask','编辑子任务',640,620,'today');F.field(p,'子任务名称','确认界面预览',28,74,584);F.field(p,'备注','核对文字、图标对齐与滚动状态。',28,154,584,78,'area');F.field(p,'截止日期','2026年9月30日',28,278,584,36,'select');F.text(p,'Time section','时间记录',28,370,584,'section');F.text(p,'Time data','开始时间   9月28日 09:30\n完成时间   尚未完成\n实际耗时   1小时 20分钟',28,412,584,'body','secondary',78);F.button(p,'继续推进',28,507,132,'secondary');F.button(p,'标记完成',176,507,132,'secondary','check','confirmations');F.rule(p,28,555,584);F.button(p,'取消',402,574,90,'secondary',null,'detail');F.button(p,'保存',508,574,104,'primary',null,'detail');
}
for(const edit of [false,true]){
 const {p}=F.modal(edit?'edit-space':'create-space',edit?'编辑空间':'新建空间',620,588,'spaces');F.field(p,'空间名称',edit?'工作':'输入空间名称',28,76,564);F.field(p,'说明',edit?'设计、协作与日常推进':'可选，简单描述这个空间',28,155,564,66,'area');F.text(p,'Color label','空间颜色',28,271,564,'meta','secondary');['#D9794F','#739AAA','#3D7467','#A78DAA','#C6A765','#C07C82','#6E8892','#8B8170'].forEach((c,i)=>F.rect(p,'Color option',28+i*45,306,28,28,c,14));F.text(p,'Icon label','空间图标',28,373,564,'meta','secondary');['briefcase','house','folder','sun','calendar','flag','list-checks','chart-bar'].forEach((v,i)=>{const a=F.board(p,'Icon option / '+v,28+i*67,408,48,44,i===0?'accentSoft':'white',12,.7);F.icon(a,v,15,13,18,i===0?'accentText':'secondary');});F.text(p,'More icons','其余图标在横向展开面板内选择',28,468,564,'caption','muted');F.rule(p,28,513,564);if(edit)F.button(p,'删除空间',28,535,108,'ghost',null,'confirmations');F.button(p,'取消',382,535,90,'secondary',null,'spaces');F.button(p,edit?'保存修改':'创建空间',488,535,104,'primary',null,'space-list');
}
{
 const b=F.new('branch','分支 / 创建与重命名',null,'分支操作保持轻量；删除分支后任务回到未分配分支，不随分支删除。');
 const d=F.dialog(b,'新建分支',40,157,550,250,'','创建分支');F.field(d,'分支名称','输入分支名称',24,69,502);
 const e=F.dialog(b,'重命名分支',626,157,550,250,'','保存');F.field(e,'分支名称','设计',24,69,502);
 const p=F.panel(b,'Branch context menu',40,447,550,226);['添加任务','重命名分支','删除分支'].forEach((t,i)=>F.text(p,'Menu item',t,24,25+i*55,502,'body',i===2?'danger':'ink',40));F.text(b,'Delete note','删除确认见“确认与保护”画板。\n分支内任务保留，并归入“未分配分支”。',655,493,500,'body','secondary',88);
}
{
 const {p}=F.modal('branch-add','添加任务到「设计」',660,604,'space-list');F.segment(p,['选择已有任务','新建任务'],0,28,78,320);F.field(p,'搜索暂不分类的任务','输入任务名称',28,132,604);[['整理参考资料',true],['准备项目演示',true],['更新协作说明',false],['归档本周文件',false]].forEach(([t,on],i)=>{const y=225+i*60;F.rect(p,'Checkbox',30,y+5,18,18,on?'orange':'white',5);if(on)F.icon(p,'check',32,y+7,14,'white');F.text(p,'Task',t,64,y,540,'body','ink',30);F.rule(p,64,y+44,568);});F.text(p,'Selection count','已选择 2 项',28,523,340,'meta','secondary');F.button(p,'取消',426,544,90,'secondary',null,'space-list');F.button(p,'添加任务',532,544,100,'primary',null,'space-list');const n=penpotUtils.findShape(s=>s.name==='Option / 新建任务',p);F.links.push({id:n.id,target:'create-task'});
}
{
 const {p}=F.modal('pairing','连接手机',500,530,'settings-sync');F.text(p,'Instruction','用手机端扫描配对码',28,76,444,'body','secondary').align='center';const q=F.board(p,'QR area / placeholder',146,132,208,208,'white',18);F.outline(q);F.icon(q,'calendar-sync',78,55,52,'accentText');F.text(q,'QR placeholder','运行时生成配对码',14,142,180,'meta','secondary').align='center';F.text(p,'Expiry','此处为设计占位，真实配对码由应用生成',28,362,444,'meta','muted').align='center';F.text(p,'Pair instruction','保持手机与 Mac 连接同一局域网',28,402,444,'body','secondary').align='center';F.button(p,'重新生成',174,458,152,'primary');
}
return F.records.slice(-8);
