await Promise.all(['Regular','Medium','Bold'].map(style=>figma.loadFontAsync({family:'Noto Sans SC',style})));
const created=[]; const vars=await figma.variables.getLocalVariablesAsync();const V=Object.fromEntries(vars.map(v=>[v.name,v]));const styles=await figma.getLocalTextStylesAsync();const S=Object.fromEntries(styles.map(s=>[s.name.replace('Seqra / ',''),s.id]));
function paint(role){return figma.variables.setBoundVariableForPaint({type:'SOLID',color:{r:1,g:1,b:1}},'color',V['color/'+role]);}
function text(parent,str,style='Body',color='text'){const n=figma.createText();n.fontName={family:'Noto Sans SC',style:'Regular'};n.textStyleId=S[style];n.characters=str;n.fills=[paint(color)];parent.appendChild(n);created.push(n.id);return n;}
function stack(parent,name,dir='VERTICAL',gap=16){const n=figma.createAutoLayout(dir);n.name=name;n.fills=[];n.itemSpacing=gap;n.primaryAxisSizingMode='AUTO';n.counterAxisSizingMode='AUTO';parent.appendChild(n);created.push(n.id);return n;}
const page=figma.root.children[0];page.name='01 · 界面与交互';const pages={screens:page.id};
for(const [key,name] of [['foundations','02 · 基础规范'],['components','03 · 组件']]){let p=figma.root.children.find(x=>x.name===name);if(!p){p=figma.createPage();p.name=name;created.push(p.id);}pages[key]=p.id;}
await figma.setCurrentPageAsync(await figma.getNodeByIdAsync(pages.foundations));
const root=stack(figma.currentPage,'Seqra / Foundations');root.x=80;root.y=80;root.resize(1280,100);root.primaryAxisSizingMode='AUTO';root.counterAxisSizingMode='FIXED';root.paddingTop=root.paddingBottom=root.paddingLeft=root.paddingRight=48;root.itemSpacing=40;root.fills=[paint('background')];
text(root,'Seqra Mac · 设计基础','Page Title');text(root,'米纸暖白 × 陶土橙 · 可编辑变量与桌面字号','Body','textSecondary');
const scope=stack(root,'Scope');text(scope,'本轮范围与保留区','Section');text(scope,'今日页、任务翻面详情与相关控件；空间内画布的外观完整保留，不纳入此次改造。','Body');text(scope,'中文设计稿：Noto Sans SC（已获确认）。Mac 实现仍使用系统字体。','Meta','textSecondary');
const colors=stack(root,'Colors');text(colors,'01  语义颜色','Section');const row=stack(colors,'Swatches','HORIZONTAL',16);
for(const role of ['background','surface','sidebar','accent','accentText','text','textSecondary']){const cell=stack(row,role,'VERTICAL',8);const rect=figma.createRectangle();rect.name='color/'+role;rect.resize(140,70);rect.fills=[paint(role)];rect.cornerRadius=8;cell.appendChild(rect);created.push(rect.id);text(cell,role,'Meta');}
const type=stack(root,'Typography');text(type,'02  字号与层级','Section');const sizes={Caption:11,Meta:12,Body:13,'Body Strong':13,Section:14,'Card Title':16,'Detail Title':18,'Page Title':22};
for(const [style,size] of Object.entries(sizes)){const r=stack(type,style,'HORIZONTAL',24);const label=text(r,style+'  /  '+size+' px','Meta','textSecondary');label.resize(200,20);text(r,'把注意力留给重要的事  Seqra 09:27',style);}
const geometry=stack(root,'Geometry');text(geometry,'03  间距与圆角','Section');const bars=stack(geometry,'Spacing','HORIZONTAL',24);for(const val of [4,8,12,16,20,24,32]){const c=stack(bars,'space/'+val,'VERTICAL',8);const r=figma.createRectangle();r.resize(val,40);r.fills=[paint('accentSoft')];r.setBoundVariable('width',V['space/'+val]);c.appendChild(r);created.push(r.id);text(c,val+'','Meta');}text(geometry,'控件圆角 8 · 卡片圆角 18 · 窗口圆角 22 · 侧栏宽 200 · 详情卡片 720 × 400','Meta','textSecondary');
const effects=stack(root,'Effects');text(effects,'04  毛玻璃与退焦','Section');text(effects,'侧栏：厚实乳白玻璃 / 24 px 背景模糊。卡片：16 px 背景模糊与柔和阴影。','Body');text(effects,'翻面后：全窗口背景 28 px 模糊，文字不可辨认；中心详情保持清晰。','Body');
text(root,'这是一套设计提案变量，不覆盖现有空间画布的配色、卡片、连线、缩放或布局。','Meta','accentText');
return {createdNodeIds:created,mutatedNodeIds:[page.id],pages,foundationFrame:root.id,bounds:{width:root.width,height:root.height},styles:Object.keys(S)};
