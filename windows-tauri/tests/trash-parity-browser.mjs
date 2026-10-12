import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { writeFile } from 'node:fs/promises';
const browser=await chromium.launch({channel:'chrome',headless:true});
const page=await browser.newPage(); const errors=[],results=[];
page.on('pageerror',e=>errors.push(e.message));
const check=(name,value=true)=>{assert.ok(value,name);results.push({name,pass:true});};
await page.addInitScript(()=>{
  const now=new Date().toISOString(), day=now.slice(0,10);
  const base={title:'',note:'',status:'待开始',priority:'中',noteColor:'paper',owner:'我',start:day,end:day,order:0,parentTaskId:null,spaceId:null,spaceModuleId:null,stepOrder:0,createdAt:now,updatedAt:now,deletedAt:now,version:1,syncStatus:'synced',lastModifiedBy:'windows'};
  window.__data={tasks:[{...base,id:'parent',title:'已删除主任务'},{...base,id:'child',title:'已删除子任务',parentTaskId:'parent',deletedAt:new Date(Date.now()-86400000).toISOString()},{...base,id:'purged',title:'彻底删除的子任务',parentTaskId:'parent',purgedAt:now},{...base,id:'live',title:'仍在进行的主任务',deletedAt:null},{...base,id:'solo',title:'独立移除的子任务',parentTaskId:'live'}],spaces:[],spaceModules:[],cycles:[]};
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    if(command==='load_planner_v2_data')return structuredClone(window.__data);
    if(command==='save_planner_v2_data'){if(window.__fail)throw '模拟保存失败';window.__data=structuredClone(args.data);return;}
    if(command==='load_daily_focus_v2')return [];
    if(command==='lan_server_status')return {running:false};return null;
  }};
});
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await page.getByRole('button',{name:'回收站',exact:true}).click();
  await page.locator('.v2-trash-row').filter({hasText:'已删除子任务'}).waitFor();
  check('individually deleted children remain recoverable',await page.locator('.v2-trash-row').count()===3);
  check('purged child is absent',await page.getByText('彻底删除的子任务',{exact:true}).count()===0);
  await page.evaluate(()=>window.__fail=true);
  await page.locator('.v2-trash-row').filter({hasText:'独立移除的子任务'}).getByRole('button',{name:'恢复',exact:true}).click();
  await page.getByRole('alert').waitFor();check('failed restore preserves trash record',await page.evaluate(()=>!!window.__data.tasks.find(t=>t.id==='solo').deletedAt));
  await page.evaluate(()=>window.__fail=false);
  await page.locator('.v2-trash-row').filter({hasText:'独立移除的子任务'}).getByRole('button',{name:'恢复',exact:true}).click();
  await page.waitForFunction(()=>!window.__data.tasks.find(t=>t.id==='solo').deletedAt);
  check('retry restores independently deleted child');
  await page.locator('.v2-trash-row').filter({hasText:'已删除子任务'}).getByRole('button',{name:'恢复',exact:true}).click();
  await page.waitForFunction(()=>window.__data.tasks.filter(t=>['parent','child'].includes(t.id)).every(t=>!t.deletedAt));
  check('child restoration restores deleted parent in same transaction');
  check('permanently removed sibling is never resurrected',await page.evaluate(()=>!!window.__data.tasks.find(t=>t.id==='purged').purgedAt&&!!window.__data.tasks.find(t=>t.id==='purged').deletedAt));
  await page.keyboard.press('Control+z');await page.waitForFunction(()=>window.__data.tasks.filter(t=>['parent','child'].includes(t.id)).every(t=>!!t.deletedAt));check('undo restores family deletion boundaries');
  await page.locator('.v2-trash-row').filter({hasText:'已删除主任务'}).getByRole('button',{name:'恢复',exact:true}).click();
  await page.waitForFunction(()=>!window.__data.tasks.find(t=>t.id==='child').deletedAt);check('parent restores children deleted on earlier dates');
  check('no uncaught errors',errors.length===0);
  await writeFile(`${process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0'}/trash-parity-browser-tests.json`,JSON.stringify({results,errors},null,2));console.log(JSON.stringify({passed:results.length,errors}));
} finally {await browser.close();}
