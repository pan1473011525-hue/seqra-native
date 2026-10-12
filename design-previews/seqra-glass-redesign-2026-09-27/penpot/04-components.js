const S=storage.seq;
S.componentsBoard=S.board(null,'04 · 组件 / 可复用主组件',1344,896,1248,1112,'paper',18);S.componentsBoard.showInViewMode=false;
const p=S.componentsBoard;
S.text(p,'Heading','组件 · 在这里统一调整',1376,928,800,'pageTitle');S.text(p,'Description','按钮、导航、卡片与日期控件使用真正的组件；页面通过实例引用。',1376,974,1080,'body','secondary');
S.components={};
S.register=(source,name,x,y,replace=true)=>{
 const copy=source.clone();p.appendChild(copy);copy.x=x;copy.y=y;copy.name=name;
 // Component masters should not inherit screen-specific navigation.
 for(const sh of [copy,...penpotUtils.findShapes(()=>true,copy)]) for(const inter of [...sh.interactions])sh.removeInteraction(inter);
 const c=penpot.library.local.createComponent([copy]);c.name=name;S.components[name]=c;
 if(replace){const parent=source.parent,px=source.x,py=source.y,index=source.parentIndex,interactions=[...source.interactions].map(i=>({trigger:i.trigger,action:i.action}));const inst=c.instance();parent.appendChild(inst);inst.x=px;inst.y=py;inst.name=source.name;inst.setParentIndex(index);for(const i of interactions)inst.addInteraction(i.trigger,i.action);source.remove();return inst;}
 return c.mainInstance();
};
S.text(p,'Section / Controls','按钮',1376,1016,300,'section');
S.newTask=S.register(S.newTask,'Button / Primary / Default',1376,1052);
const hover=S.components['Button / Primary / Default'].mainInstance().clone();hover.detach();p.appendChild(hover);hover.x=1528;hover.y=1052;S.fill(hover,'orangeHover');S.components['Button / Primary / Hover']=penpot.library.local.createComponent([hover]);S.components['Button / Primary / Hover'].name='Button / Primary / Hover';
const pressed=hover.clone();pressed.detach();p.appendChild(pressed);pressed.x=1680;pressed.y=1052;S.fill(pressed,'orangePressed');S.components['Button / Primary / Pressed']=penpot.library.local.createComponent([pressed]);S.components['Button / Primary / Pressed'].name='Button / Primary / Pressed';
S.inherit=S.register(S.inherit,'Button / Secondary / Default',1848,1052);
S.settings=S.register(S.settings,'Button / Settings',1984,1052);S.trash=S.register(S.trash,'Button / Trash',2088,1052);
['默认','悬停','按下'].forEach((t,i)=>S.text(p,'State label / '+t,t,1376+i*152,1094,128,'caption','muted'));
S.text(p,'Section / Navigation','导航与日期',1376,1140,320,'section');
S.navItems[0]=S.register(S.navItems[0],'Navigation / Selected',1376,1176);
S.navItems[1]=S.register(S.navItems[1],'Navigation / Default',1576,1176);
S.date=S.register(S.date,'Date / Existing navigation',1796,1176);
S.text(p,'Section / Cards','任务卡片 · 正面',1376,1256,350,'section');
S.card1=S.register(S.card1,'Task / Front / In progress',1376,1296);
S.card2=S.register(S.card2,'Task / Front / Pending',1880,1296);
S.text(p,'Section / Detail','任务卡片 · 背面',1376,1552,450,'section');
S.back=S.register(S.back,'Task / Back / Detail',1376,1592);
S.text(p,'Note / Back','720 × 400\n子任务、备注分别裁切\n文字与图标均可编辑\n实际滚动与 3D 翻面见交互规范',2136,1600,380,'body','secondary',120);
// Action references point to the new instance. Restore back navigation explicitly.
S.backReturn=penpotUtils.findShape(sh=>sh.name==='Action / 翻回',S.back);
S.backReturn.addInteraction('click',{type:'navigate-to',destination:S.main,animation:{type:'dissolve',duration:180,easing:'ease-out'}});
return {components:Object.values(S.components).map(c=>({name:c.name,id:c.id})),board:p.id};
