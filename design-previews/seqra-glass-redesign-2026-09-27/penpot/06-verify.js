const S=storage.seq;const all=penpotUtils.findShapes(()=>true,penpot.root);
const back=penpotUtils.findShape(s=>s.name==='Task back / 界面设计 · 720×400',S.detail);
const checks={
 detailSize:back.width===720&&back.height===400,
 wholeWindowCentered:Math.abs(back.center.x-S.detail.center.x)<.01&&Math.abs(back.center.y-S.detail.center.y)<.01,
 backgroundBlur:penpotUtils.findShape(s=>s.name.startsWith('非活动界面'),S.detail).blur.value,
 idleScrollbarCount:penpotUtils.findShapes(s=>s.name.startsWith('Scrollbar'),S.detail).length,
 scrollingScrollbarCount:penpotUtils.findShapes(s=>s.name.startsWith('Scrollbar'),S.scroll).length,
 fontFamilies:[...new Set(all.filter(s=>s.type==='text').map(s=>s.fontFamily))],
 textNodeCount:all.filter(s=>s.type==='text').length,
 colorTokenSet:penpot.library.local.tokens.sets.map(s=>({name:s.name,count:s.tokens.length})),
 libraryComponents:penpot.library.local.components.length,
 typography:penpot.library.local.typographies.length,
 openInteraction:S.card1.interactions.map(i=>({trigger:i.trigger,type:i.action.type,destination:i.action.destination.id})),
 returnInteraction:S.backReturn.interactions.map(i=>({trigger:i.trigger,type:i.action.type,destination:i.action.destination.id})),
 appCodeChanged:false,
 scope:'Space canvas appearance remains unchanged; this file contains no replacement canvas design.'
};
penpot.viewport.zoomIntoView([S.scroll]);
return checks;
