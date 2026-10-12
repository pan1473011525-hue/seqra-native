// Based on figma-generate-library createVariableCollection/createSemanticTokens helpers.
const createdNodeIds=[];
const existing=await figma.variables.getLocalVariableCollectionsAsync();
if(existing.some(c=>c.name==='Seqra / Primitives')) throw new Error('Foundations already exist: inspect before retry.');
async function createVariableCollection(name,modeNames){const collection=figma.variables.createVariableCollection(name);const modeIds={};collection.renameMode(collection.modes[0].modeId,modeNames[0]);modeIds[modeNames[0]]=collection.modes[0].modeId;return {collection,modeIds};}
function rgba(hex){return {r:parseInt(hex.slice(0,2),16)/255,g:parseInt(hex.slice(2,4),16)/255,b:parseInt(hex.slice(4,6),16)/255,a:hex.length===8?parseInt(hex.slice(6,8),16)/255:1};}
const prim=await createVariableCollection('Seqra / Primitives',['Value']);
const sem=await createVariableCollection('Seqra / Color',['Rice paper']);
const geo=await createVariableCollection('Seqra / Dimensions',['Value']);
const variables={};
function variable(coll,mode,name,type,value,scopes){const v=figma.variables.createVariable(name,coll,type);v.setValueForMode(mode,value);v.scopes=scopes;v.setVariableCodeSyntax('iOS','SeqraGlassTokens.'+name.replaceAll('/','_'));variables[name]=v;return v;}
const colors={paper:'FBF7F2',surface:'FFFDFA',sidebar:'F1EBE3F0',white:'FFFFFF',glass:'FFFFFFB8',glassStrong:'FFFDFAF5',ink:'282725',secondary:'676660',muted:'89857D',orange:'D9794F',accentText:'9E4B2E',accentSoft:'F6E5DA',border:'DDD6CD',hairline:'EAE4DC',success:'3D7467',scrim:'FBF7F236',shade:'493D321F',orangeHover:'CB6941',orangePressed:'B65734'};
for(const [n,h] of Object.entries(colors))variable(prim.collection,prim.modeIds.Value,'primitive/'+n,'COLOR',rgba(h),[]);
const roles={background:'paper',surface:'surface',sidebar:'sidebar',glass:'glass',glassStrong:'glassStrong',text:'ink',textSecondary:'secondary',textMuted:'muted',accent:'orange',accentText:'accentText',accentSoft:'accentSoft',border:'border',hairline:'hairline',white:'white',success:'success',scrim:'scrim',accentHover:'orangeHover',accentPressed:'orangePressed'};
for(const [role,p] of Object.entries(roles)){const textRole=role.startsWith('text');variable(sem.collection,sem.modeIds['Rice paper'],'color/'+role,'COLOR',figma.variables.createVariableAlias(variables['primitive/'+p]),textRole?['TEXT_FILL']:['FRAME_FILL','SHAPE_FILL','STROKE_COLOR']);}
const metrics={'space/4':4,'space/6':6,'space/8':8,'space/12':12,'space/16':16,'space/20':20,'space/24':24,'space/32':32,'radius/control':8,'radius/chip':12,'radius/card':18,'radius/window':22,'size/control':32,'size/nav':36,'size/sidebar':200,'size/frontWidth':438,'size/frontHeight':216,'size/detailWidth':720,'size/detailHeight':400,'blur/background':28,'blur/sidebar':24,'blur/card':16};
for(const [name,value] of Object.entries(metrics))variable(geo.collection,geo.modeIds.Value,name,'FLOAT',value,[name.startsWith('space')?'GAP':name.startsWith('radius')?'CORNER_RADIUS':name.startsWith('blur')?'EFFECT_FLOAT':'WIDTH_HEIGHT']);
const shadow=(radius,y,a)=>({type:'DROP_SHADOW',color:{r:0.23,g:0.18,b:0.14,a},offset:{x:0,y},radius,spread:0,visible:true,blendMode:'NORMAL'});
const effectDefs={'Seqra / Glass / Sidebar':[{type:'BACKGROUND_BLUR',blurType:'NORMAL',radius:24,visible:true}],'Seqra / Glass / Card':[{type:'BACKGROUND_BLUR',blurType:'NORMAL',radius:16,visible:true},shadow(24,8,0.06)],'Seqra / Glass / Control':[shadow(4,1,0.05)],'Seqra / Elevation / Detail':[shadow(50,18,0.20)],'Seqra / Focus / Background blur':[{type:'LAYER_BLUR',blurType:'NORMAL',radius:28,visible:true}]};
const effects={};for(const [name,values] of Object.entries(effectDefs)){const s=figma.createEffectStyle();s.name=name;s.effects=values;effects[name]=s.id;}
return {createdNodeIds,collections:[prim.collection,sem.collection,geo.collection].map(c=>({id:c.id,name:c.name,modes:c.modes})),variables:Object.fromEntries(Object.entries(variables).map(([n,v])=>[n,v.id])),effects,summary:{variables:Object.keys(variables).length,primitive:Object.keys(colors).length,color:Object.keys(roles).length,dimensions:Object.keys(metrics).length},scope:'Today + centered task details only; space canvas excluded'};
