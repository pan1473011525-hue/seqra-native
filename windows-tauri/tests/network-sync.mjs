import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
const app = fileURLToPath(new URL('../',import.meta.url));
const dir = await mkdtemp(join(tmpdir(),'seqra-sync-contract-'));
try {
  const output = join(dir,'network.mjs');
  const input = join(dir,'entry.ts');
  await writeFile(input,['lanSyncV2','seqraRequest','securePairing'].map(name=>`export * from ${JSON.stringify(join(app,`src/services/${name}.ts`))};`).join('\n'));
  await build({entryPoints:[input],bundle:true,platform:'node',format:'esm',outfile:output});
  const m = await import(pathToFileURL(output));
  const pin = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
  assert.equal(m.buildSyncOrigin({host:'192.168.1.10',port:'3101'}),'https://192.168.1.10:3101');
  assert.equal(m.buildSyncOrigin({host:'127.0.0.1',port:'3100'}),'http://127.0.0.1:3100');
  for (const host of ['http://192.168.1.10','https://user:pass@host','https://host/api','https://host?x=1','http://0.0.0.0']) assert.throws(()=>m.buildSyncOrigin({host,port:'3100'}));
  const qr = {app:'Seqra',type:'seqra-pairing',version:3,server:'https://192.168.1.10:3101',pairingCode:'123456',expiresAt:new Date(Date.now()+60000).toISOString(),security:{transport:'tls-certificate-pinning',certificateSHA256:pin}};
  assert.equal(m.parsePairingPayload(JSON.stringify(qr)).config.certificateSHA256,pin);
  assert.throws(()=>m.parsePairingPayload(JSON.stringify({...qr,expiresAt:'2020-01-01'})));
  assert.throws(()=>m.parsePairingPayload(JSON.stringify({...qr,security:{...qr.security,certificateSHA256:'wrong'}})));
  const calls=[],acks=[];
  let rows=[{id:'external',date:'2026-10-12',task_id:'other-device-task',sort_order:0,deleted_at:null},{id:'old',date:'2026-10-12',task_id:'remove-me',sort_order:1,deleted_at:null}];
  let outbox=[{id:'a',date:'2026-10-12',taskId:'my-task',kind:'add'},{id:'b',date:'2026-10-12',taskId:'remove-me',kind:'remove'},{id:'c',date:'2026-10-12',taskId:'',kind:'reorder',orderedTaskIds:['my-task']}];
  let failRemove=false;
  global.window={__TAURI_INTERNALS__:{invoke:async(command,args)=>{
    if(command==='load_daily_focus_outbox_v2')return structuredClone(outbox);
    if(command==='acknowledge_daily_focus_outbox_v2'){acks.push(...args.ids);outbox=outbox.filter(m=>!args.ids.includes(m.id));return;}
    if(command==='get_or_create_device_identity')return {deviceId:'windows',publicKeyRawBase64:'unused'};
    assert.equal(command,'seqra_http_request');const r=args.request;calls.push(r);assert.equal(r.certificateSHA256,pin);
    const body=r.body?JSON.parse(r.body):null;
    if(r.url.endsWith('/sync/push')){
      assert.equal(body.syncProtocolVersion,5);
      return {status:200,body:JSON.stringify({ok:true,data:{accepted:[{id:'task',version:4,task:{id:'task',title:'accepted',updated_at:'later',deleted_at:'deleted'}}],rejected:[],spaceAccepted:[],spaceRejected:[],moduleAccepted:[],moduleRejected:[]}})};
    }
    let result;
    if(r.method==='GET')result=rows;
    if(r.method==='POST'){result={id:'new',date:body.date,task_id:body.task_id,sort_order:3};rows.push(result);}
    if(r.method==='DELETE'){if(failRemove)return {status:500,body:JSON.stringify({ok:false,error:{message:'offline'}})};result=rows.find(x=>x.id==='old');result.deleted_at='now';}
    if(r.method==='PATCH'){assert.deepEqual(body.items.map(i=>i.id),['new','external']);result={};}
    return {status:200,body:JSON.stringify({ok:true,data:result})};
  }}};
  const config={host:'https://192.168.1.10',port:'3101',deviceId:'windows',certificateSHA256:pin};
  const local={tasks:[{id:'task',title:'local',version:3,syncStatus:'pending_update',updatedAt:'early',purgedAt:'purged',startedAt:'start',completedAt:'end'}],spaces:[],spaceModules:[],cycles:[]};
  const before=structuredClone(local);
  const pushed=await m.lanSyncV2.push(config,local);
  assert.deepEqual(local,before,'accepted reply must not mutate input or undo snapshots');
  assert.equal(pushed.data.tasks[0].version,4);assert.equal(pushed.data.tasks[0].purgedAt,'purged');assert.equal(pushed.data.tasks[0].startedAt,'start');
  const merged=m.lanSyncV2.merge(local,{...local,tasks:[{...local.tasks[0],title:'remote',version:4,updatedAt:'later',syncStatus:'synced'}]});
  assert.equal(merged.data.tasks[0].title,'local');assert.equal(merged.conflicts.length,1);
  const equivalent=m.lanSyncV2.merge({...local,tasks:[{...local.tasks[0],version:0}]},{...local,tasks:[{...local.tasks[0],version:12,syncStatus:'synced'}]});
  assert.equal(equivalent.conflicts.length,0);assert.equal(equivalent.data.tasks[0].version,12,'same content rebases after server change');
  const parent={...local.tasks[0],id:'parent',spaceId:'alive',spaceModuleId:'branch',parentTaskId:null};
  const child={...local.tasks[0],id:'child',spaceId:'deleted',spaceModuleId:'gone',parentTaskId:'parent'};
  const graph={tasks:[parent,child],spaces:[{id:'alive'},{id:'deleted',deletedAt:'deleted'}],spaceModules:[{id:'branch',spaceId:'alive'},{id:'gone',spaceId:'deleted'}],cycles:[]};
  const normalized=m.normalizeSyncRelations(graph);
  assert.equal(normalized.tasks[1].spaceId,'alive');assert.equal(normalized.tasks[1].spaceModuleId,'branch');assert.equal(graph.tasks[1].spaceId,'deleted','normalization never mutates input');
  const deletedBranch=m.normalizeSyncRelations({...graph,spaceModules:[{id:'branch',spaceId:'alive',deletedAt:'deleted'}]});
  assert.equal(deletedBranch.tasks[0].spaceModuleId,null);assert.equal(deletedBranch.tasks[1].spaceModuleId,null);
  failRemove=true;await assert.rejects(()=>m.syncFocusMutations(config),/offline/);assert.deepEqual(acks,['a']);assert.deepEqual(outbox.map(m=>m.id),['b','c']);
  failRemove=false;assert.equal(await m.syncFocusMutations(config),2);assert.deepEqual(acks,['a','b','c']);assert(rows.find(r=>r.id==='external'&&!r.deleted_at));
  console.log('Windows network contracts passed: secure origin/pairing, protocol 5, immutable reconciliation, explicit conflicts, authority rebase, durable partial outbox, preserving peer focus, reorder.');
} finally { await rm(dir,{recursive:true,force:true}); }
