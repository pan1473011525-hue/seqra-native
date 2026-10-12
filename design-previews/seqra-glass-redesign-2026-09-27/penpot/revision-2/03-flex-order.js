const items=penpotUtils.findShapes(s=>s.type==='board'&&s.flex&&s.flex.dir==='row'&&s.name!=='Sidebar footer');
for(const b of items){b.flex.dir='row-reverse';if(b.flex.justifyContent==='start')b.flex.justifyContent='end';}
return {corrected:items.length};
