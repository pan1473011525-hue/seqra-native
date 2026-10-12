import { build } from 'esbuild';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';
const dir = await mkdtemp(join(tmpdir(), 'seqra-progress-'));
const file = join(dir, 'progress.mjs');
try {
  await build({entryPoints:['src/domain/taskProgress.ts'],bundle:true,platform:'node',format:'esm',outfile:file});
  const {advanceTask,progressUpdate,applyHistory}=await import(file);
  const time='2026-10-12T12:00:00Z';
  const parent={id:'parent',title:'任务',note:'初始说明',status:'待开始',priority:'中',owner:'我',start:'2026-10-12',end:'2026-10-12',order:10,stepOrder:0,noteColor:'paper',deletedAt:null,createdAt:time,updatedAt:time,version:4,syncStatus:'synced',lastModifiedBy:'windows'};
  const child={...parent,id:'child',title:'子任务',note:'',parentTaskId:'parent'};
  const original={tasks:[parent,child],spaces:[],spaceModules:[],cycles:[]};
  let manual=new Set(), results=[];
  function check(name,fn){fn();results.push({name,pass:true});}
  let data=original;
  check('metadata edit does not start task',()=>{data=progressUpdate(data,'parent',{owner:'同事'},manual,time);assert.equal(data.tasks[0].status,'待开始');});
  check('note edit advances planning',()=>{data=progressUpdate(data,'parent',{note:'开始梳理'},manual,time);assert.equal(data.tasks[0].status,'规划中');});
  check('starting step advances parent and stamps start',()=>{data=progressUpdate(data,'child',{status:'推进中'},manual,time);assert.equal(data.tasks[0].status,'推进中');assert.equal(data.tasks[1].startedAt,time);});
  const beforeDone=data;
  check('child completion does not complete parent',()=>{data=progressUpdate(data,'child',{status:'已完成'},manual,time);assert.equal(data.tasks[0].status,'推进中');assert.equal(data.tasks[1].completedAt,time);});
  check('undo restores timing and leaves server version intact',()=>{const synced={...data,tasks:data.tasks.map(t=>({...t,version:9,syncStatus:'synced'}))};const undone=applyHistory(synced,data,beforeDone,time);assert.equal(undone.tasks[1].completedAt,undefined);assert.equal(undone.tasks[1].version,9);assert.equal(undone.tasks[1].syncStatus,'pending_update');});
  check('reopening child clears completion without regressing parent',()=>{data=progressUpdate(data,'child',{status:'待开始'},manual,time);assert.equal(data.tasks[0].status,'推进中');assert.equal(data.tasks[1].completedAt,null);assert.equal(data.tasks[1].startedAt,time);});
  check('manual parent status disables automation',()=>{data=progressUpdate(data,'parent',{status:'待开始'},manual,time);data=progressUpdate(data,'child',{status:'已完成'},manual,time);assert(manual.has('parent'));assert.equal(data.tasks[0].status,'待开始');});
  check('resume follows existing child activity',()=>{manual.delete('parent');assert.equal(advanceTask(data.tasks[0],'推进中',manual).status,'推进中');});
  check('completed parent remains completed',()=>{assert.equal(advanceTask({...parent,status:'已完成'},'规划中',new Set()).status,'已完成');});
  check('changing parent ownership cascades children',()=>{const moved=progressUpdate(original,'parent',{spaceId:'s',spaceModuleId:'b'},new Set(),time);assert(moved.tasks.every(t=>t.spaceId==='s'&&t.spaceModuleId==='b'));});
  check('history leaves unrelated remote change intact',()=>{const edited=progressUpdate(original,'parent',{note:'编辑'},new Set(),time);const current={...edited,tasks:edited.tasks.map(t=>({...t,owner:'远端同事'}))};const undone=applyHistory(current,edited,original,time);assert.equal(undone.tasks[0].owner,'远端同事');assert.equal(undone.tasks[0].note,'初始说明');});
  check('undo create produces tombstone preventing remote resurrection',()=>{const empty={...original,tasks:[]};const undone=applyHistory(original,original,empty,time);assert(undone.tasks.every(t=>t.deletedAt===time&&t.syncStatus==='pending_delete'));const redone=applyHistory(undone,empty,original,time);assert(redone.tasks.every(t=>!t.deletedAt));});
  check('blank task and missing parent edits rejected',()=>{assert.throws(()=>progressUpdate(original,'parent',{title:' '},new Set(),time));assert.throws(()=>progressUpdate({...original,tasks:[child]},'child',{note:'x'},new Set(),time));});
  await writeFile(`${process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0'}/progress-tests.json`,JSON.stringify({results},null,2));
  console.log(`${results.length} progress/history checks passed`);
} finally {await rm(dir,{recursive:true,force:true});}
