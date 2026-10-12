const S=storage.seq;
if(!S||penpot.currentFile.id!=='9187c8ec-7c9d-8051-8008-b421ca65ccef')throw new Error('Restore correct file first');
const all=penpotUtils.findShapes(()=>true),boards=all.filter(s=>s.type==='board');
const child=(p,n)=>p.children.find(s=>s.name===n);
const fill=(s,c,a=1)=>{s.fills=[{fillColor:S.c[c]||c,fillOpacity:a}];};
const stroke=(s,a=.5)=>{s.strokes=[{strokeColor:'#FFFFFF',strokeOpacity:a,strokeWidth:1,strokeAlignment:'inner',strokeStyle:'solid'}];};
const shadow=(s,blur,y,a)=>{s.shadows=[{style:'drop-shadow',offsetX:0,offsetY:y,blur,spread:0,color:{color:'#493D32',opacity:a}}];};
const row=(b,gap,padding,justify='center')=>{
 let f=b.flex||b.addFlexLayout();f.dir='row-reverse';f.wrap='nowrap';f.alignItems='center';f.justifyContent=justify;f.columnGap=gap;f.rowGap=0;f.horizontalSizing='fix';f.verticalSizing='fix';f.horizontalPadding=padding;f.verticalPadding=0;
 return f;
};
const fitText=t=>{t.growType='auto-width';t.verticalAlign='center';t.align='left';t.resize(t.width,Number(t.fontSize)*Number(t.lineHeight));};
let counts={controls:0,status:0,navigation:0,cards:0};
// Native flex containers center the icon and the actual label width as a unit.
for(const b of boards){
 const label=child(b,'Label'),icon=b.children.find(s=>s.name.startsWith('Icon /'));
 if((b.name.startsWith('Button /')||['Action / 翻回','Action / 标记完成','Previous date','Next date'].includes(b.name))&&b.height===32){
  if(label)fitText(label);
  row(b,8,10);b.borderRadius=11;


  const primary=label&&['新建任务','标记完成'].includes(label.characters);
  if(primary){stroke(b,.18);shadow(b,5,2,.06);}else{fill(b,'white',.42);b.strokes=[];shadow(b,3,1,.025);}
  counts.controls++;
 }
 if(b.name.startsWith('Status /')){
  const t=child(b,'Status label');if(t)fitText(t);
  row(b,6,10);b.borderRadius=13;b.strokes=[];counts.status++;
 }
 if((b.name.startsWith('Navigation /')||b.name.startsWith('Space /'))&&b.height===36){
  const t=b.children.find(s=>s.type==='text');if(t)fitText(t);
  row(b,16,16,'start');b.borderRadius=14;counts.navigation++;
 }
 if(b.name==='Action / 查看详情'){
  fitText(label);row(b,8,8);
  b.fills=[];b.strokes=[];b.shadows=[];b.borderRadius=12;
 }
 if(b.name==='Action / 编辑任务'){
  fitText(label);row(b,10,0,'start');
 }
 if(b.name.startsWith('Subtask /')){
  const t=child(b,'Label');if(t){t.y=b.y;t.resize(t.width,b.height);t.verticalAlign='center';}
 }
 if(b.name==='Task list / 接下来'){
  b.fills=[];b.strokes=[];b.shadows=[];b.borderRadius=0;
  b.y=b.parent.y+460;
 }
 if(b.name==='Sidebar / 高不透明毛玻璃'){
  S.grad(b,'sidebar','paper',.94,.96);
 }
 // All foreground cards and their component masters use the same softer contour.
 if(b.width===480&&b.height===216){
  b.borderRadius=24;stroke(b,.9);shadow(b,22,6,.05);counts.cards++;
  S.grad(b,'white','surface',.86,.67);
  const title=child(b,'Task title'),summary=child(b,'Task summary');
  if(title)title.y=b.y+62;if(summary)summary.y=b.y+92;
  const track=child(b,'Progress track'),value=child(b,'Progress value'),count=child(b,'Progress count');
  if(track){track.y=b.y+132;track.resize(224,3);fill(track,'hairline',.75);}
  if(value){value.y=b.y+132;value.resize(56,3);}
  if(count){count.x=b.x+260;count.y=b.y+124;count.resize(64,18);}
  const proj=child(b,'Project'),due=child(b,'Due date');
  if(proj){proj.x=b.x+49;proj.y=b.y+181;proj.resize(114,22);}
  if(due){due.x=b.x+184;due.y=b.y+181;due.resize(92,22);}
  const cal=child(b,'Icon / calendar');if(cal)cal.x=b.x+160;
  const action=child(b,'Action / 查看详情');if(action){action.x=b.x+352;action.y=b.y+177;action.resize(108,30);}
  const haze=child(b,'暖橙透光');if(haze){haze.opacity=.6;haze.blur={value:48};}
 }
 if(b.width===720&&b.height===400){
  b.borderRadius=24;stroke(b,.95);shadow(b,42,16,.16);
  S.grad(b,'white','surface',.98,.95);counts.cards++;
  for(const n of ['Header divider','Footer divider','Column divider','Metadata divider']){const s=child(b,n);if(s)fill(s,'border',n==='Column divider'?.32:.45);}
  const title=child(b,'Task title');if(title){title.y=b.y+24;title.resize(260,32);}
  for(const n of ['Project','Due date','Priority']){const t=child(b,n);if(t){t.y=b.y+68;t.resize(t.width,24);}}
 }
}
for(const s of all){
 if(s.name==='Sidebar hairline')fill(s,'border',.3);
 if(s.name==='Section divider')fill(s,'border',.4);
 if(s.name==='Row divider')fill(s,'hairline',.4);
 if(s.name==='米纸底色')S.grad(s,'white','paper',1,1);
 // Single-line rows center the actual text vertically inside their row.
 if(s.type==='text'&&s.parent?.name.startsWith('Task row /')){s.y=s.parent.y;s.resize(s.width,s.parent.height);s.verticalAlign='center';}
}
// Subtle light behind the glass gives it depth without adding decorative content.
for(const b of boards.filter(s=>s.name==='应用界面 · 翻卡时整体虚化'||s.name==='非活动界面 / 整体强虚化 28')){
 if(!child(b,'Ambient / warm light')){
  const a=S.ellipse(b,'Ambient / warm light',b.x+850,b.y+80,420,'accentSoft',.3);a.blur={value:100};a.setParentIndex(1);
  const c=S.ellipse(b,'Ambient / lower light',b.x+280,b.y+460,420,'white',.7);c.blur={value:100};c.setParentIndex(2);
 }
}
for(const t of all.filter(s=>s.type==='text'&&s.name==='Note / Back'))t.characters='720 × 400\n头部与操作区固定\n子任务、备注独立滚动\n图标与文字统一居中\n3D 翻面见交互规范';
penpot.viewport.zoomIntoView([S.main]);
return counts;
