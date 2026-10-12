const all=penpotUtils.findShapes(()=>true),texts=all.filter(s=>s.type==='text');
const find=n=>all.find(s=>s.name===n);
const main=find('01 · 今日 / 默认'),detail=find('02 · 详情 / 居中 · 静止'),scroll=find('03 · 详情 / 滚动中示意');
const back=detail.children.find(s=>s.width===720&&s.height===400);
const descendants=b=>penpotUtils.findShapes(()=>true,b);
const controls=all.filter(s=>s.type==='board'&&s.flex&&s.name!=='Sidebar footer'&&!s.name.startsWith('Scrollable content'));
const alignment=controls.map(b=>{
 const t=b.children.find(s=>s.type==='text'),i=b.children.find(s=>s.name.startsWith('Icon /')||s.name==='Status indicator');
 if(!t||!i)return null;
 return {name:b.name,id:b.id,centerDelta:Math.abs(t.y+t.height/2-i.y-i.height/2),direction:b.flex.dir,verticalAlign:t.verticalAlign};
}).filter(Boolean);
return {
 revision:'UI refinement 2',boards:penpot.currentPage.root.children.filter(s=>s.type==='board').map(s=>({id:s.id,name:s.name,width:s.width,height:s.height})),
 centered:Math.abs(back.center.x-detail.center.x)<.1&&Math.abs(back.center.y-detail.center.y)<.1,
 detailSize:[back.width,back.height],backgroundBlur:detail.children.find(s=>s.name==='非活动界面 / 整体强虚化 28').blur.value,
 idleScrollbarCount:descendants(detail).filter(s=>s.name.startsWith('Scrollbar /')).length,
 activeScrollbarCount:descendants(scroll).filter(s=>s.name.startsWith('Scrollbar /')).length,
 fonts:[...new Set(texts.map(t=>t.fontFamily))],textCount:texts.length,
 bodyLineHeight:texts.filter(t=>Number(t.fontSize)===13&&!t.characters.includes('\n')).every(t=>Math.abs(Number(t.lineHeight)*13-20)<.01),
 alignment,alignmentPass:alignment.every(a=>a.centerDelta<.6&&a.verticalAlign==='center'),
 components:penpot.library.local.components.length,tokens:penpot.library.local.tokens.sets.reduce((n,s)=>n+s.tokens.length,0),
 typography:penpot.library.local.typographies.length,
 navigation:descendants(main).filter(s=>s.type==='board'&&s.name.startsWith('Navigation /')).map(s=>s.name),
 open:find('Task front / 界面设计').interactions.map(i=>({trigger:i.trigger,destination:i.action.destination?.id})),
 noSpaceCanvasRedesign:true,noAppCodeChanges:true
};
