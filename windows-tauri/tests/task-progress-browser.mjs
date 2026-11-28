import { createRequire } from 'node:module';
import { mkdir,writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url); const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const out=process.env.SEQRA_TEST_OUTPUT||'../docs/verification/Seqra-Windows-2.8.0';await mkdir(out,{recursive:true});
const browser=await chromium.launch({channel:'chrome',headless:true});const page=await browser.newPage({viewport:{width:1248,height:760},timezoneId:'Asia/Shanghai'});
const errors=[];page.on('pageerror',e=>errors.push(e.message));const results=[];const check=(name,value=true)=>{assert.ok(value,name);results.push({name,pass:true});};
await page.addInitScript(()=>{
  const day=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Shanghai'}).format(new Date());const now=new Date().toISOString();
  const base={note:'',status:'待开始',priority:'中',noteColor:'paper',owner:'我',start:day,end:day,order:10,parentTaskId:null,spaceId:null,spaceModuleId:null,stepOrder:0,createdAt:now,updatedAt:now,deletedAt:null,version:1,syncStatus:'synced',lastModifiedBy:'windows'};
  window.__data={tasks:[{...base,id:'parent',title:'主任务'},{...base,id:'step1',title:'子任务一',parentTaskId:'parent'},{...base,id:'step2',title:'子任务二',parentTaskId:'parent',stepOrder:1},{...base,id:'other',title:'其他任务'}],spaces:[],spaceModules:[],cycles:[]};window.__focus={};window.__calls=[];window.__delay=60;window.__failSave=false;
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    window.__calls.push({command,args:structuredClone(args)});
    if(command==='load_planner_v2_data')return structuredClone(window.__data);
    if(command==='save_planner_v2_data'){await new Promise(r=>setTimeout(r,window.__delay));if(window.__failSave)throw '模拟写入失败';window.__data=structuredClone(args.data);return;}
    if(command==='load_daily_focus_v2')return window.__focus[args.date]||[];
    if(command==='save_daily_focus_v2'){await new Promise(r=>setTimeout(r,window.__delay));window.__focus[args.date]=args.taskIds;return;}
    if(command==='get_task_folder_link')return null;
    if(command==='lan_server_status')return {running:false,port:3100};
    return null;
  }};
});
const taskStatus=async(id,status)=>page.waitForFunction(([id,status])=>window.__data.tasks.find(t=>t.id===id).status===status,[id,status]);
const detail=page.getByRole('dialog',{name:'任务详情',exact:true});
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await page.locator('[data-task-id="parent"]').click();await detail.waitFor();
  await detail.getByRole('textbox',{name:'任务备注',exact:true}).dblclick();await detail.getByRole('textbox',{name:'任务备注',exact:true}).fill('开始梳理方案');await detail.getByRole('button',{name:'保存备注',exact:true}).click();await taskStatus('parent','规划中');
  check('note advances automatic parent to planning');
  await detail.getByRole('button',{name:'任务更多操作',exact:true}).click();await page.getByRole('menuitem',{name:'关闭跟随子任务进度',exact:true}).click();
  await page.waitForFunction(()=>JSON.parse(localStorage.getItem('seqra.v2.manualStatusIDs')||'[]').includes('parent'));
  await detail.locator('.v2-detail-step').first().getByRole('button',{name:'标记为已完成',exact:true}).click();await taskStatus('step1','已完成');
  check('manual parent does not advance from completed child',await page.evaluate(()=>window.__data.tasks.find(t=>t.id==='parent').status)==='规划中');
  check('completed child records real start and completion times',await page.evaluate(()=>{const t=window.__data.tasks.find(t=>t.id==='step1');return !!t.startedAt&&!!t.completedAt;}));
  await detail.getByRole('button',{name:'任务更多操作',exact:true}).click();await page.getByRole('menuitem',{name:'跟随子任务进度',exact:true}).click();await taskStatus('parent','推进中');check('resume follow derives child activity');
  await detail.getByRole('button',{name:'完成编辑',exact:true}).click();await detail.waitFor({state:'detached'});
  await page.keyboard.press('Control+z');await taskStatus('parent','规划中');
  check('undo restores follow preference',await page.evaluate(()=>JSON.parse(localStorage.getItem('seqra.v2.manualStatusIDs')).includes('parent')));
  await page.keyboard.press('Control+y');await taskStatus('parent','推进中');
  check('redo restores follow preference',await page.evaluate(()=>!JSON.parse(localStorage.getItem('seqra.v2.manualStatusIDs')).includes('parent')));
  await page.evaluate(()=>window.__failSave=true);await page.keyboard.press('Control+z');await page.getByRole('alert').waitFor();
  check('failed undo retains current state',await page.evaluate(()=>window.__data.tasks.find(t=>t.id==='parent').status)==='推进中');
  await page.evaluate(()=>window.__failSave=false);await page.keyboard.press('Control+z');await taskStatus('parent','规划中');check('failed undo retains history for retry');
  await page.keyboard.press('Control+y');await taskStatus('parent','推进中');
  await page.locator('[data-task-id="parent"]').click();await detail.waitFor();await detail.getByRole('button',{name:'标记完成',exact:true}).click();
  const confirm=page.getByRole('dialog',{name:'确认完成任务',exact:true});await confirm.waitFor();
  await confirm.getByRole('button',{name:'取消',exact:true}).focus();
  for(let i=0;i<8;i++){await page.keyboard.press('Tab');check(`central completion keeps Tab focus ${i+1}`,await confirm.evaluate(el=>el.contains(document.activeElement)));}
  await page.keyboard.press('Escape');await confirm.waitFor({state:'detached'});
  check('Escape cancels only top completion dialog',await detail.isVisible());
  check('cancel leaves unfinished parent and child untouched',await page.evaluate(()=>window.__data.tasks.find(t=>t.id==='parent').status!=='已完成'&&window.__data.tasks.find(t=>t.id==='step2').status==='待开始'));
  await detail.getByRole('button',{name:'标记完成',exact:true}).click();await confirm.waitFor();await confirm.getByRole('button',{name:'标记完成',exact:true}).click();await taskStatus('parent','已完成');
  check('explicit confirmation completes parent without falsely completing child',await page.evaluate(()=>window.__data.tasks.find(t=>t.id==='step2').status==='待开始'));
  await detail.getByRole('button',{name:'重新打开',exact:true}).click();await taskStatus('parent','待开始');
  await page.evaluate(()=>{window.__storageSet=Storage.prototype.setItem;Storage.prototype.setItem=function(key,value){if(key==='seqra.v2.manualStatusIDs')throw new DOMException('test quota','QuotaExceededError');return window.__storageSet.call(this,key,value);};});
  await detail.getByRole('textbox',{name:'任务备注',exact:true}).dblclick();await detail.getByRole('textbox',{name:'任务备注',exact:true}).fill('偏好保存失败也不能丢失任务正文');await detail.getByRole('button',{name:'保存备注',exact:true}).click();
  await page.waitForFunction(()=>window.__data.tasks.find(t=>t.id==='parent').note==='偏好保存失败也不能丢失任务正文');
  await page.waitForTimeout(100);
  check('preference storage failure does not leave committed task state stale',await detail.getByRole('button',{name:'保存备注',exact:true}).count()===0);
  await page.evaluate(()=>Storage.prototype.setItem=window.__storageSet);
  await detail.getByRole('button',{name:'完成编辑',exact:true}).click();await detail.waitFor({state:'detached'});
  await page.locator('[data-task-id="parent"]').click({button:'right'});await page.getByRole('menuitem',{name:'设为今日重点',exact:true}).click();
  await page.locator('[data-task-id="other"]').click({button:'right'});await page.getByRole('menuitem',{name:'设为今日重点',exact:true}).click();
  await page.waitForFunction(()=>Object.values(window.__focus).some(ids=>ids.length===2));check('rapid independent focus saves retain both tasks');
  check('no uncaught errors',errors.length===0);
  await writeFile(`${out}/task-progress-browser-tests.json`,JSON.stringify({results,errors,scope:'Isolated Tauri in-memory repository mock'},null,2));console.log(JSON.stringify({passed:results.length,errors}));
} catch(error) { await writeFile(`${out}/task-progress-browser-tests.json`,JSON.stringify({results,errors,failure:String(error)},null,2));throw error; }
finally { await browser.close(); }
