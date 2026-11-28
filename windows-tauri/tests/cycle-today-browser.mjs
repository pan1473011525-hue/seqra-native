import { createRequire } from 'node:module';
import { writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url);
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const out=process.env.SEQRA_TEST_OUTPUT||'../docs/verification/Seqra-Windows-2.8.0';
const browser=await chromium.launch({channel:'chrome',headless:true});
const page=await browser.newPage({viewport:{width:1248,height:760},timezoneId:'Asia/Shanghai'});
const errors=[],results=[];page.on('pageerror',error=>errors.push(error.message));
const check=(name,value=true)=>{assert.ok(value,name);results.push({name,pass:true});};
await page.addInitScript(()=>{
  const now=new Date(),day=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Shanghai'}).format(now);
  const year=now.getFullYear(),month=now.getMonth();
  const format=d=>`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;
  const end=format(new Date(year,Math.floor(month/3)*3+3,0));window.__quarterEnd=end;
  const base={note:'核对页面与交互。',status:'推进中',priority:'中',noteColor:'paper',owner:'我',start:day,end:day,order:10,spaceId:'space',spaceModuleId:'branch',cycleId:null,parentTaskId:null,stepOrder:0,createdAt:now.toISOString(),updatedAt:now.toISOString(),deletedAt:null,purgedAt:null,version:0,syncStatus:'pending_create',lastModifiedBy:'windows'};
  window.__data={tasks:[{...base,id:'focus-a',title:'完成新一轮界面设计'},{...base,id:'focus-b',title:'准备下周计划'}, {...base,id:'next-a',title:'整理参考资料'}, {...base,id:'next-b',title:'确认沟通提纲的详细安排'}, {...base,id:'quarter-last',title:'季度最后一天任务',start:end,end}, {...base,id:'carry',title:'跨期延续任务',start:format(new Date(year,Math.floor(month/3)*3,-5))}],spaces:[{id:'space',name:'工作',description:'',icon:'folder',createdAt:base.createdAt,updatedAt:base.updatedAt}],spaceModules:[{id:'branch',spaceId:'space',name:'设计',sortOrder:0,createdAt:base.createdAt,updatedAt:base.updatedAt}],cycles:[]};
  window.__focus={[day]:['focus-a','focus-b']};window.__calls=[];
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    window.__calls.push({command,args:structuredClone(args)});
    if(command==='load_planner_v2_data')return structuredClone(window.__data);
    if(command==='save_planner_v2_data'){window.__data=structuredClone(args.data);return;}
    if(command==='load_daily_focus_v2')return window.__focus[args.date]||[];
    if(command==='save_daily_focus_v2'){window.__focus[args.date]=args.taskIds;return;}
    if(command==='load_daily_focus_all_v2'||command==='list_backups')return [];
    if(command==='lan_server_status')return {running:false,port:3100};
    if(command==='get_task_folder_link')return null;
    return null;
  }};
});
const detail=page.getByRole('dialog',{name:'任务详情',exact:true});
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await page.locator('.v2-focus-card').first().waitFor();
  check('paper primary action uses approved white label',await page.evaluate(()=>getComputedStyle(document.documentElement).getPropertyValue('--on-accent').trim()==='#FFFFFF'));
  const relations=await page.locator('.v2-task-row-relation').evaluateAll(nodes=>nodes.map(node=>({x:node.getBoundingClientRect().x,text:node.textContent})));
  check('today relation folder and branch share aligned column',relations.length>=2&&relations.every(row=>row.text==='工作 / 设计'&&Math.abs(row.x-relations[0].x)<1));
  await page.locator('.v2-focus-card[data-task-id="focus-a"]').focus();await page.keyboard.press('Alt+ArrowDown');
  await page.waitForFunction(()=>Object.values(window.__focus).some(ids=>ids.join(',')==='focus-b,focus-a'));
  check('keyboard focus reorder persists without opening detail',await detail.count()===0);
  await page.locator('.v2-focus-card[data-task-id="focus-a"]').dragTo(page.locator('.v2-focus-card[data-task-id="focus-b"]'),{targetPosition:{x:5,y:80}});
  await page.waitForFunction(()=>Object.values(window.__focus).some(ids=>ids.join(',')==='focus-a,focus-b'));
  check('drag focus reorder persists and leaves detail closed',await detail.count()===0);
  await page.screenshot({animations:'disabled',path:`${out}/11-today-relations.png`});
  await page.getByRole('button',{name:'周期',exact:true}).click();
  await page.getByRole('button',{name:'季度视图',exact:true}).click();
  const last=page.locator('.v2-gantt-task[data-task-id="quarter-last"]');await last.waitFor();
  const spans=await page.locator('.v2-gantt').evaluate(el=>({width:el.getBoundingClientRect().width,scroll:el.scrollWidth,cols:el.querySelectorAll('.v2-gantt-scale').length}));
  check('quarter includes final day with no timeline overflow',spans.scroll<=Math.ceil(spans.width));
  const lastBar=page.locator('.v2-gantt-bar[data-task-id="quarter-last"]');
  check('quarter final day bar is visible',await lastBar.isVisible());
  await last.focus();await page.keyboard.press('Enter');await detail.waitFor();check('timeline title keyboard opens detail');
  await detail.getByRole('button',{name:'完成编辑',exact:true}).click();await detail.waitFor({state:'detached'});
  await lastBar.focus();await page.keyboard.press('Space');await detail.waitFor();check('timeline bar keyboard opens detail');
  await detail.getByRole('button',{name:'完成编辑',exact:true}).click();await detail.waitFor({state:'detached'});
  await last.focus();await page.keyboard.press('Shift+F10');await page.getByRole('menuitem',{name:'编辑',exact:true}).waitFor();
  check('timeline keyboard context menu exposes edit');await page.keyboard.press('Escape');
  await page.getByRole('button',{name:'跨期未完成',exact:true}).click();
  check('carryover filter only shows unfinished prior-period tasks',await page.locator('.v2-gantt-task').count()===1&&await page.locator('.v2-gantt-task[data-task-id="carry"]').count()===1);
  await page.getByRole('combobox',{name:'按截止日筛选'}).selectOption(await page.evaluate(()=>window.__quarterEnd));
  check('deadline replaces carryover review filter',await page.locator('.v2-gantt-task').count()===1&&await last.count()===1);
  await page.getByRole('button',{name:'显示全部日期',exact:true}).click();
  check('clear review restores all timeline tasks',await page.locator('.v2-gantt-task').count()===6);
  for(const width of [1040,1248]) {
    await page.setViewportSize({width,height:760});
    check(`quarter fits ${width}`,await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  }
  await page.screenshot({animations:'disabled',path:`${out}/12-cycle-quarter.png`});
  check('no uncaught browser errors',errors.length===0);
  await writeFile(`${out}/cycle-today-browser-tests.json`,JSON.stringify({results,errors,scope:'Isolated Tauri command mock in Chromium'},null,2));
  console.log(JSON.stringify({passed:results.length,errors}));
} finally {await browser.close();}
