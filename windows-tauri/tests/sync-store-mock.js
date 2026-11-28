const now='2026-10-12T00:00:00Z',day=new Date().toLocaleDateString('en-CA');window.__day=day;
const base={note:'',status:'待开始',priority:'中',noteColor:'paper',owner:'我',start:day,end:day,order:10,parentTaskId:null,spaceId:null,spaceModuleId:null,stepOrder:0,createdAt:now,updatedAt:now,deletedAt:null,version:42,syncStatus:'synced',lastModifiedBy:'windows'};
const task=(id,title)=>({...base,id,title});
window.__data={tasks:[task('local','本机新增'),task('same','相同内容'),{...task('conflict','本机冲突稿'),syncStatus:'pending_update'}],spaces:[],spaceModules:[],cycles:[]};
const toServer=t=>({id:t.id,title:t.title,description:t.note,status:t.status,priority:t.priority,note_color:t.noteColor,owner_name:t.owner,start_date:t.start,due_date:t.end,sort_order:t.order,project_id:t.spaceId,space_module_id:t.spaceModuleId,parent_task_id:t.parentTaskId,step_order:t.stepOrder,created_at:t.createdAt,updated_at:t.updatedAt,deleted_at:t.deletedAt,version:t.version,last_modified_by:t.lastModifiedBy});
window.__server=[toServer({...task('same','相同内容'),version:12}),toServer({...task('conflict','服务端冲突稿'),version:7}),toServer({...task('remote','远端新增'),version:3})];
window.__calls=[];window.__saved=[];window.__outbox=[];window.__ack=[];window.__nativeFocus=[];window.__remoteFocus=[{id:'peer-focus',date:day,task_id:'remote',sort_order:0,created_at:now,updated_at:now,deleted_at:null}];window.__running=false;
window.__authority='previous-server';
window.__nativeFocus=[{id:'legacy-focus',date:day,taskId:'local',sortOrder:0,createdAt:now,updatedAt:now,deletedAt:null}];
window.__outbox=[{id:'old-server-removal',date:day,taskId:'remote',kind:'remove'}];
localStorage.setItem('seqra.lanSync.config',JSON.stringify({host:'https://192.168.1.30',port:'3101',certificateSHA256:'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',deviceId:'paired-windows'}));
window.__TAURI_INTERNALS__={invoke:async(cmd,args={})=>{
  window.__calls.push({cmd,args:structuredClone(args)});
  if(cmd==='prepare_sync_authority_v2'){
    if(window.__authority===args.serverId)return false;
    window.__authority=args.serverId;
    for(const list of [window.__data.tasks,window.__data.spaces,window.__data.spaceModules])for(const row of list){row.version=0;row.syncStatus=row.deletedAt?'pending_delete':'pending_create';}
    window.__outbox=window.__nativeFocus.filter(r=>!r.deletedAt).map(r=>({id:`seed-${r.id}`,date:r.date,taskId:r.taskId,kind:'add'}));
    return true;
  }
  if(cmd==='load_planner_v2_data')return structuredClone(window.__data);
  if(cmd==='save_planner_v2_data'){window.__data=structuredClone(args.data);window.__saved.push(structuredClone(args.data));return;}
  if(cmd==='load_daily_focus_v2')return window.__nativeFocus.filter(r=>r.date===args.date&&!r.deletedAt).map(r=>r.taskId);
  if(cmd==='load_daily_focus_all_v2')return structuredClone(window.__nativeFocus);
  if(cmd==='load_daily_focus_outbox_v2')return structuredClone(window.__outbox);
  if(cmd==='acknowledge_daily_focus_outbox_v2'){window.__ack.push(...args.ids);window.__outbox=window.__outbox.filter(m=>!args.ids.includes(m.id));return;}
  if(cmd==='replace_daily_focus_from_sync'){const pending=new Set(window.__outbox.map(m=>m.date));window.__nativeFocus=[...window.__nativeFocus.filter(r=>pending.has(r.date)),...structuredClone(args.rows).filter(r=>!pending.has(r.date))];return;}
  if(cmd==='load_work_activities_v2')return [];
  if(cmd==='lan_server_status')return {running:window.__running,port:3101};
  if(cmd==='start_lan_server'){window.__running=true;return {running:true,port:3101};}
  if(cmd==='stop_lan_server'){window.__running=false;return {running:false,port:3101};}
  if(cmd==='get_or_create_device_identity')return {deviceId:'windows',publicKeyRawBase64:'mock'};
  if(cmd==='discover_local_network')return {resolvedServerUrl:'https://192.168.1.20:3101'};
  if(cmd!=='seqra_http_request')return null;
  const r=args.request,u=new URL(r.url),body=r.body?JSON.parse(r.body):null;
  if(window.__failLocal&&u.hostname==='127.0.0.1')throw new Error('模拟本机同步失败');
  if(u.pathname==='/health')return {status:200,body:JSON.stringify({ok:true,service:'seqra-lan-server',protocol:{minimum:5,maximum:5},serverId:'current-server'})};
  let value=[];
  if(u.pathname==='/api/v1/tasks'){
    if(window.__holdPull){window.__waiting=true;await new Promise(resolve=>window.__releasePull=resolve);window.__holdPull=false;window.__waiting=false;}
    value=structuredClone(window.__server);
  }else if(u.pathname==='/api/v1/sync/push'){
    const accepted=[],rejected=[];
    for(const row of body.tasks){const old=window.__server.find(t=>t.id===row.id);if(old&&row.version!==old.version){rejected.push({id:row.id,reason:'version_conflict',serverVersion:old.version,task:structuredClone(old)});continue;}const next={...row,version:old?old.version+1:1,updated_at:new Date().toISOString()};window.__server=[...window.__server.filter(t=>t.id!==row.id),next];accepted.push({id:row.id,version:next.version,task:next});}
    value={accepted,rejected,spaceAccepted:[],spaceRejected:[],moduleAccepted:[],moduleRejected:[]};
  }else if(u.pathname==='/api/v1/daily-task-placements'&&r.method==='GET')value=structuredClone(window.__remoteFocus);
  else if(u.pathname==='/api/v1/daily-task-placements'&&r.method==='POST'){value={id:'local-focus',date:body.date,task_id:body.task_id,sort_order:1,created_at:now,updated_at:now,deleted_at:null};window.__remoteFocus=[...window.__remoteFocus.filter(p=>p.task_id!==body.task_id),value];}
  else if(u.pathname.startsWith('/api/v1/daily-task-placements/')&&r.method==='DELETE'){if(window.__failFocus)return {status:500,body:JSON.stringify({ok:false,error:{message:'模拟重点同步失败'}})};const id=u.pathname.split('/').pop();const row=window.__remoteFocus.find(r=>r.id===id);row.deleted_at=new Date().toISOString();value=row;}
  else if(u.pathname==='/api/v1/devices')value=[];
  else if(u.pathname.endsWith('/pairing/generate')){window.__qrGenerated=true;value={pairingCode:'123456',qrPayload:'{}',expiresAt:new Date(Date.now()+120000).toISOString(),serverURL:'https://192.168.1.20:3101'};}
  return {status:200,body:JSON.stringify({ok:true,data:value})};
}};
