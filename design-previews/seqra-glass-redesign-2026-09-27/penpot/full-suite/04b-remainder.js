const F=storage.full;
{
 const b=F.new('search','搜索 / 结果与无匹配', '今日','按任务标题、备注、负责人搜索；结果最多10项，回车打开详情。');const p=F.panel(b,'Search results',666,82,550,416);F.text(p,'Query','界面',22,18,500,'bodyStrong');F.rule(p,20,57,510);[['完成新一轮界面设计','工作 / 设计 · 推进中'],['确认界面预览','工作 / 设计 · 子任务'],['整理界面参考资料','工作 / 规划 · 待开始']].forEach(([t,d],i)=>{const r=F.board(p,'Search result',10,74+i*94,530,84,i===0?'accentSoft':null,14,.55);F.text(r,'Title',t,14,14,500,'bodyStrong');F.text(r,'Metadata',d,14,48,500,'meta','secondary');F.links.push({id:r.id,target:'detail'});});F.text(p,'Keyboard hints','↑ ↓ 选择   ↵ 打开   Esc 关闭',22,379,500,'caption','muted');const q=F.panel(b,'Search / no result',270,510,550,166);F.icon(q,'search',24,29,20,'muted');F.text(q,'Empty title','没有找到匹配的任务',60,23,440,'bodyStrong');F.text(q,'Empty help','试试更短的关键词，或搜索备注与负责人。',24,79,500,'body','secondary');
}
{
 const b=F.new('confirmations','确认 / 删除与完成',null,'破坏性操作逐次确认；恢复操作使用轻提示。确认文案说明结果与任务去向。');F.dialog(b,'将任务移到回收站？',40,153,566,248,'“整理旧版参考资料”会在回收站保留15天，期间可恢复。','移到回收站',true);F.dialog(b,'永久删除这个任务？',640,153,566,248,'任务及其子任务将永久删除，无法恢复。','永久删除',true);F.dialog(b,'仍有 6 项子任务未完成',40,435,566,248,'可以继续完成主任务，子任务将保留当前状态。','完成主任务');F.dialog(b,'删除空间「工作」？',640,435,566,248,'空间将被移除，任务保留并归入“暂不分类”。','删除空间',true);
}
{
 const b=F.new('confirmations-more','确认 / 分支、设备与清空',null,'补齐批量删除、分支移除、设备移除和模型密钥删除的确认。');F.dialog(b,'清空回收站？',40,153,566,248,'回收站中的全部任务将永久删除，无法恢复。','清空回收站',true);F.dialog(b,'删除分支「设计」？',640,153,566,248,'分支中的任务会保留，并移至“未分配分支”。','删除分支',true);F.dialog(b,'移除这台设备？',40,435,566,248,'移除后将停止与此设备同步；再次连接需要重新配对。','移除设备',true);F.dialog(b,'删除此接口密钥？',640,435,566,248,'仅移除本机保存的接口密钥，不删除已有工作总结。','删除密钥',true);
}
{
 const b=F.new('empty-states','空状态 / 今日、任务、空间与回收站',null,'空白页保留实际可用的下一步，正文使用常规字号，留白负责提供呼吸感。');[['今日还没有重点任务','从任务中挑选今天最重要的几件事。','查看任务','tasks','sun'],['暂时没有任务','记录一件想做的事，慢慢推进。','新建任务','create-task','list-checks'],['创建你的第一个空间','把相关任务归到一起，之后再慢慢细分。','新建空间','create-space','folder'],['回收站是空的','已删除的任务会暂时保留在这里。',null,null,'trash-2']].forEach(([t,d,a,k,ic],i)=>{const p=F.panel(b,'Empty / '+t,40+(i%2)*600,153+Math.floor(i/2)*278,566,248);F.icon(p,ic,266,29,26,'muted');F.text(p,'Title',t,24,89,518,'cardTitle').align='center';F.text(p,'Description',d,24,131,518,'body','secondary').align='center';if(a)F.button(p,a,223,183,120,'secondary',null,k);});
}
{
 const b=F.new('feedback','反馈 / 加载、成功与失败',null,'示意状态仅用于设计验收；不会触发同步、备份、接口调用或真实删除。');
 const items=[['已继承 2 项重点任务','今日重点已更新。','green'],['没有可继承的重点任务','上一日没有未完成重点，或已全部继承。','secondary'],['备份完成','已保存至本机备份目录。','green'],['备份失败','无法写入备份目录，请检查权限后重试。','danger'],['同步中…','正在与已配对设备交换更新。','secondary'],['暂时无法连接手机','确认手机与 Mac 处于同一局域网，然后重试。','danger'],['连接成功','模型服务可以正常使用。','green'],['连接失败','检查接口地址、模型名称与密钥后重试。','danger']];items.forEach(([t,d,c],i)=>{const p=F.panel(b,'Feedback / '+t,40+(i%2)*600,151+Math.floor(i/2)*136,566,115);F.rect(p,'Status indicator',22,27,7,7,F.c[c]||c,3.5);F.text(p,'Title',t,42,20,498,'bodyStrong',c);F.text(p,'Description',d,22,62,522,'meta','secondary',36);});
}
{
 const b=F.new('summary-loading','工作总结 / 生成与异常',null,'保留生成中可取消、无依据、接口失败与重试等状态。');const p=F.panel(b,'Generating',40,153,566,248);F.text(p,'Title','正在整理这段时间的工作…',24,28,518,'cardTitle');[440,478,372].forEach((w,i)=>F.rect(p,'Skeleton line',24,89+i*28,w,9,'hairline',4,.65));F.button(p,'取消生成',412,188,130,'secondary',null,'summary');const q=F.panel(b,'Generation error',640,153,566,248);F.text(q,'Title','总结暂时未能生成',24,28,518,'cardTitle');F.text(q,'Reason','连接模型服务失败，已有总结仍然保留。\n检查设置后再试一次。',24,85,518,'body','secondary',72);F.button(q,'模型设置',258,188,132,'secondary',null,'settings-model');F.button(q,'重试',414,188,126,'primary',null,'summary');F.dialog(b,'当前周期暂无可用记录',40,435,566,248,'调整周期，或先记录任务的推进情况。','返回数据');F.dialog(b,'本地摘要已生成',640,435,566,248,'无需外部模型，已根据当前任务记录整理摘要。','查看总结');
}
{
 const b=F.new('metric-detail','任务操作 / 指标明细与更多',null,'任务详情集中展开；不显示于卡片正面的次要操作集中在更多菜单，保持功能可达。');const p=F.panel(b,'Metric task popover',40,155,690,444);F.text(p,'Title','逾期任务 · 2 项',24,23,642,'section');F.taskrow(p,'确认项目交付清单',82,'工作 / 沟通','9月26日',null,642,24);F.taskrow(p,'补充设计说明',143,'工作 / 设计','9月27日',null,642,24);F.text(p,'Tip','点击任务，在软件中心打开详情卡。',24,385,642,'meta','muted');const q=F.panel(b,'Task menu',768,155,438,482);['设为今日重点','编辑任务','编辑备注','关联 Finder 文件夹','打开关联文件夹','重新关联文件夹','移除文件夹关联','移到回收站'].forEach((t,i)=>{const r=F.board(q,'Action / '+t,10,13+i*56,418,48,null,11);F.text(r,'Label',t,14,0,386,'body',i===7?'danger':'ink',48);F.links.push({id:r.id,target:i===1?'edit-task':i===2?'edit-note':i===7?'confirmations':'feedback'});});F.text(b,'Folder error','关联文件夹不可用：提示重新关联；保留原任务内容。',40,666,1110,'body','secondary');
}
{
 const {p}=F.modal('edit-note','编辑备注',720,400,'today');F.field(p,'备注','减少首屏字段，保留操作入口。\n重点打磨卡片翻面与背景虚化。\n详情统一在窗口中心展开。',28,72,664,166,'area');F.text(p,'Keyboard hint','⌘ Enter 保存 · Esc 取消',28,316,420,'meta','muted');F.button(p,'取消',482,338,90,'secondary',null,'detail');F.button(p,'保存',588,338,104,'primary',null,'detail');
}
return F.records.slice(-10);
