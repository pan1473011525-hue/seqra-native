const boards=penpotUtils.findShapes(s=>s.type==='board');
for(const b of boards){
 if(b.name.startsWith('Task row /')||b.name.startsWith('Subtask /')){
  for(const s of b.children)if(s.name==='Task completion'||s.name==='Checkbox'||s.name.startsWith('Icon /'))s.y=b.y+(b.height-s.height)/2;
 }
 if(b.name==='Date navigation / 保留现有组件'||b.name==='Date / Existing navigation'){
  const t=b.children.find(s=>s.name==='Date label');if(t)t.y=b.y+(b.height-t.height)/2;
 }
}
return {aligned:true};
