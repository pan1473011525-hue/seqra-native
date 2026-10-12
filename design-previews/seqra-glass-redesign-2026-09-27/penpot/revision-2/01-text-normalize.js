if(penpot.currentFile.id!=='9187c8ec-7c9d-8051-8008-b421ca65ccef')throw new Error('Wrong file');
const texts=penpotUtils.findShapes(s=>s.type==='text');
const heights={11:16,12:18,13:20,14:22,16:24,18:28,22:32};
for(const t of texts){
 const size=Number(t.fontSize),multi=t.characters.includes('\n');
 t.lineHeight=String(t.name==='Notes body'?1.9:(heights[size]||size*1.5)/size);
 t.verticalAlign=multi?'top':'center';
}
return {normalized:texts.length,samples:texts.filter(t=>t.characters==='新建任务').map(t=>({id:t.id,lineHeight:t.lineHeight,verticalAlign:t.verticalAlign}))};
