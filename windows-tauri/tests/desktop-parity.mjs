// Isolated browser contract test. Does not open or mutate the user's SQLite DB.
import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const out = process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0';
await mkdir(out, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome', headless: true });
const page = await browser.newPage({ viewport: { width: 1248, height: 760 }, timezoneId: 'Asia/Shanghai' });
const errors = [];
page.on('pageerror', error => errors.push(error.message));
await page.addInitScript(() => {
  const day = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Shanghai' }).format(new Date());
  const prev = new Date(`${day}T12:00:00+08:00`); prev.setDate(prev.getDate() - 1);
  const yesterday = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Shanghai' }).format(prev);
  const base = { note:'先确定方向，再打磨细节。', status:'推进中', priority:'中', noteColor:'paper', owner:'我', start:day, end:day, order:10, spaceId:'space-work', spaceModuleId:'branch-design', cycleId:null, parentTaskId:null, stepOrder:0, createdAt:new Date().toISOString(), updatedAt:new Date().toISOString(), deletedAt:null, version:0, syncStatus:'pending_create', lastModifiedBy:'windows' };
  window.__testData = { tasks:[{...base,id:'design',title:'完成新一轮界面设计',priority:'高',note:Array.from({length:22},(_,i)=>`备注 ${i+1}：核对页面与交互。`).join('\n')},{...base,id:'plan',title:'准备下周计划',status:'待开始'}, {...base,id:'research',title:'整理参考资料'}, ...Array.from({length:12},(_,i)=>({...base,id:`step-${i}`,title:`检查第 ${i+1} 项交互`,parentTaskId:'design',stepOrder:i,status:i<2?'已完成':'待开始'}))], spaces:[{id:'space-work',name:'工作',description:'项目与设计',color:'#315E73',icon:'folder',createdAt:base.createdAt,updatedAt:base.updatedAt,version:0,syncStatus:'pending_create',lastModifiedBy:'windows'}],spaceModules:[{id:'branch-design',spaceId:'space-work',name:'设计',sortOrder:0,createdAt:base.createdAt,updatedAt:base.updatedAt,version:0,syncStatus:'pending_create',lastModifiedBy:'windows'}],cycles:[] };
  window.__focus = {[day]:['design','plan'],[yesterday]:['research','plan']};
  window.__calls=[];
  window.__TAURI_INTERNALS__ = { invoke:async (command,args={})=>{
    window.__calls.push({command,args:structuredClone(args)});
    if(command==='load_planner_v2_data') return structuredClone(window.__testData);
    if(command==='save_planner_v2_data') { if(window.__saveDelay) await new Promise(r=>setTimeout(r, window.__saveDelay)); if(window.__failSave) throw new Error('测试：磁盘不可写'); window.__testData=structuredClone(args.data); return; }
    if(command==='load_daily_focus_v2') return window.__focus[args.date]||[];
    if(command==='save_daily_focus_v2') { window.__focus[args.date]=args.taskIds; return; }
    if(command==='list_backups') return [];
    if(command==='load_desktop_preferences') return {launchAtLogin:false,closeAction:'hide',restoreWindowState:true};
    if(command==='load_daily_focus_all_v2') return [];
    if(command==='load_work_activities_v2') return [];
    if(command==='summary_settings') return {provider:'deepseek',model:'deepseek-chat',endpoint:'https://api.deepseek.com',hasKey:false};
    if(command==='summary_history') return [];
    if(command==='open_seqra_data_directory') return;
    if(command==='lan_server_status') return {running:false,port:3100};
    if(command==='get_task_folder_link') return null;
    return null;
  }};
});
const results=[];
const check=(name,value)=>{assert.ok(value,name);results.push({name,pass:true});};
try {
  await page.goto(process.env.SEQRA_TEST_URL || 'http://127.0.0.1:1420');
  await page.locator('.v2-focus-card').first().waitFor();
  check('two-column shell',await page.locator('.v2-context').count()===0);
  check('sidebar is 200px',Math.round((await page.locator('.v2-sidebar').boundingBox()).width)===200);
  await page.screenshot({animations:"disabled",path:`${out}/01-today.png`});
  await page.getByRole('button',{name:'继承重点',exact:true}).click();
  await page.waitForFunction(()=>Object.values(window.__focus).some(ids=>ids.join(',')==='design,plan,research'));
  check('inherit preserves existing order and skips duplicate',true);
  await page.locator('[data-task-id="design"]').first().click();
  await page.getByRole('dialog',{name:'任务详情',exact:true}).waitFor();
  await page.waitForTimeout(400);
  for(const width of [1040,1248,1600]) {
    await page.setViewportSize({width,height:760});
    const box=await page.locator('.v2-detail-card').boundingBox();
    check(`detail 720x400 centered at ${width}`,Math.abs(box.width-720)<1&&Math.abs(box.height-400)<1&&Math.abs(box.x+360-width/2)<1&&Math.abs(box.y+200-380)<1);
  }
  await page.setViewportSize({width:1248,height:760});
  await page.screenshot({animations:"disabled",path:`${out}/02-detail.png`});
  check('two independent overflow regions',await page.locator('.v2-detail-scroll').evaluateAll(nodes=>nodes.length===2&&nodes.every(n=>n.scrollHeight>n.clientHeight)));
  await page.getByRole('textbox',{name:'任务备注',exact:true}).dblclick();await page.getByRole('textbox',{name:'任务备注',exact:true}).fill('保存后的备注');
  await page.getByRole('button',{name:'保存备注',exact:true}).click();
  await page.waitForFunction(()=>window.__testData.tasks.find(t=>t.id==='design').note==='保存后的备注');
  check('inline note persists through repository',true);
  // Fast independent edits must survive asynchronous repository writes.
  await page.evaluate(()=>window.__saveDelay=100);
  const stepChecks=page.locator('.v2-detail-step .v2-checkbox');
  await stepChecks.nth(2).click(); await stepChecks.nth(3).click();
  await page.waitForFunction(()=>['step-2','step-3'].every(id=>window.__testData.tasks.find(t=>t.id===id).status==='已完成'));
  check('queued edits do not overwrite one another',true);
  await page.evaluate(()=>window.__saveDelay=0);
  await page.getByRole('button',{name:'编辑任务',exact:true}).click();
  const edit=page.getByRole('dialog',{name:'编辑任务',exact:true});
  await edit.locator('.v2-menufield-trigger').first().click();
  await edit.locator('.v2-menufield-row').filter({hasText:'暂不关联'}).click();
  await edit.getByRole('button',{name:'保存修改',exact:true}).click();
  await edit.waitFor({state:'detached'});
  check('parent move atomically updates all steps',await page.evaluate(()=>window.__testData.tasks.filter(t=>t.id==='design'||t.parentTaskId==='design').every(t=>!t.spaceId&&!t.spaceModuleId)));
  await page.locator('.v2-detail-card').focus();
  await page.keyboard.press('Escape');
  await page.locator('.v2-detail-card').waitFor({state:'detached'});
  check('focus restored to origin',await page.evaluate(()=>document.activeElement?.getAttribute('data-task-id')==='design'));
  await page.getByRole('button',{name:'新建任务',exact:true}).click();
  await page.getByPlaceholder('任务标题').fill('失败时应保留草稿');
  const callsBefore=await page.evaluate(()=>window.__calls.filter(c=>c.command==='save_planner_v2_data').length);
  await page.getByPlaceholder('任务标题').press('Control+z');
  check('text undo does not mutate application history',await page.evaluate(()=>window.__calls.filter(c=>c.command==='save_planner_v2_data').length)===callsBefore);
  await page.getByPlaceholder('任务标题').fill('失败时应保留草稿');
  await page.evaluate(()=>window.__failSave=true);
  await page.getByRole('button',{name:'创建任务',exact:true}).click();
  await page.getByRole('alert').waitFor();
  check('save error retains task editor',await page.getByRole('dialog',{name:'新建任务',exact:true}).count()===1);
  await page.evaluate(()=>window.__failSave=false);
  await page.getByRole('button',{name:'创建任务',exact:true}).click();
  await page.getByRole('dialog',{name:'新建任务',exact:true}).waitFor({state:'detached'});
  check('retry saves exactly one task',await page.evaluate(()=>window.__testData.tasks.filter(t=>t.title==='失败时应保留草稿').length===1));
  for(const [label,file] of [['周期','03-cycle'],['任务','04-tasks'],['数据','05-data'],['设置','06-settings'],['回收站','07-trash']]) {
    await page.getByRole('button',{name:label,exact:true}).first().click();
    await page.screenshot({animations:"disabled",path:`${out}/${file}.png`});
    check(`${label} has no page overflow`,await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  }
  await page.locator('.v2-space-item').first().click();
  await page.screenshot({animations:"disabled",path:`${out}/09-canvas.png`});
  check('space canvas remains available',await page.locator('.v2-canvas').count()===1);
  await page.getByRole('button',{name:'设置',exact:true}).click();
  await page.getByRole('button',{name:'夜青',exact:true}).click();
  check('night theme uses light text',await page.evaluate(()=>getComputedStyle(document.documentElement).getPropertyValue('--text-primary').trim()==='#F2F3F7'));
  await page.screenshot({animations:"disabled",path:`${out}/08-night.png`});
  check('no uncaught errors',errors.length===0);
  await writeFile(`${out}/browser-tests.json`,JSON.stringify({results,errors,scope:'Chromium with isolated in-memory Tauri command mock; not Windows runtime validation'},null,2));
  console.log(JSON.stringify({passed:results.length,errors}));
} finally { await browser.close(); }
