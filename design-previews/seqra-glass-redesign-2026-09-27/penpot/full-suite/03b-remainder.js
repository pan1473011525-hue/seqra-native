const F=storage.full;const old=penpotUtils.findShape(s=>s.getPluginData('suite-key')==='branch');if(old)old.remove();F.records=F.records.filter(r=>r.key!=='branch');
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
