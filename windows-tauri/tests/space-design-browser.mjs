// Isolated Tauri mock: no user's database, credentials or external requests.
import { createRequire } from 'node:module';
import { mkdir,writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url);const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const out=process.env.SEQRA_TEST_OUTPUT||'../docs/verification/Seqra-Windows-2.8.0';await mkdir(out,{recursive:true});
const browser=await chromium.launch({channel:'chrome',headless:true});const page=await browser.newPage({viewport:{width:1248,height:760},timezoneId:'Asia/Shanghai'});
const errors=[];page.on('pageerror',e=>errors.push(e.message));const results=[];const check=(name,value=true)=>{assert.ok(value,name);results.push({name,pass:true});};
await page.addInitScript(()=>{
  const now=new Date().toISOString(),day=new Intl.DateTimeFormat('en-CA').format(new Date()),cutoff=new Date();cutoff.setHours(0,0,0,0);cutoff.setDate(cutoff.getDate()-14);
  const meta={createdAt:now,updatedAt:now,deletedAt:null,version:1,syncStatus:'synced',lastModifiedBy:'windows'};
  const base={...meta,note:'',status:'待开始',priority:'中',noteColor:'paper',owner:'我',start:day,end:day,order:10,parentTaskId:null,spaceId:null,spaceModuleId:null,stepOrder:0};
  window.__data={tasks:[
    {...base,id:'branch-task',title:'分支任务',spaceId:'space',spaceModuleId:'branch'},
    {...base,id:'space-task',title:'本空间未分支任务',spaceId:'space'},
    {...base,id:'other-task',title:'其他空间未分支任务',spaceId:'other-space'},
    {...base,id:'unclassified-done',title:'未分类已完成',status:'已完成',order:1},
    {...base,id:'unclassified',title:'未分类待开始',order:2},
    {...base,id:'stale',title:'本地零点前更新',note:'working',status:'规划中',order:3,updatedAt:new Date(cutoff.getTime()-1).toISOString()},
    {...base,id:'fresh',title:'本地零点后更新',note:'working',status:'规划中',order:4,updatedAt:new Date(cutoff.getTime()+60000).toISOString()},
  ],spaces:[{...meta,id:'space',name:'原空间',description:'原描述',color:'#34C08B',icon:'house'},{...meta,id:'other-space',name:'其他空间',description:'',color:'#F5A623',icon:'rocket'}],spaceModules:[{...meta,id:'branch',spaceId:'space',name:'原分支',sortOrder:10}],cycles:[]};
  window.__calls=[];window.__focus={};window.__failSave=false;window.__pending=0;window.__delay=100;
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    window.__calls.push({command,args:structuredClone(args)});
    if(command==='load_planner_v2_data')return structuredClone(window.__data);
    if(command==='save_planner_v2_data'){window.__pending++;try{await new Promise(r=>setTimeout(r,window.__delay));if(window.__failSave)throw '模拟磁盘写入失败';window.__data=structuredClone(args.data);}finally{window.__pending--;}return;}
    if(command==='load_daily_focus_v2')return window.__focus[args.date]||[];
    if(command==='save_daily_focus_v2'){window.__focus[args.date]=args.taskIds;return;}
    return null;
  }};
});
const button=(scope,name)=>scope.getByRole('button',{name,exact:true});
const dialog=name=>page.getByRole('dialog',{name,exact:true});
const detail=dialog('任务详情');
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await button(page,'我的空间').click();
  check('overview uses one Shell title matching Penpot12',await page.locator('.v2-header-title').innerText()==='我的空间'&&await page.getByRole('heading',{name:'我的空间',exact:true}).count()===1);
  check('overview has two spacious cards and real task/branch counts',await page.locator('.v2-space-card').count()===2&&await page.locator('.v2-space-card').first().locator('.v2-space-card-counts').innerText()==='2 项任务 · 1 个分支'&&await page.locator('.v2-space-card').first().evaluate(el=>el.getBoundingClientRect().height>=260));
  await button(page,'原空间空间更多操作').click();await page.getByRole('menuitem',{name:'编辑空间',exact:true}).click();await dialog('编辑空间').waitFor();
  check('overview menu edits the selected real space',await dialog('编辑空间').getByRole('textbox',{name:'名称',exact:true}).inputValue()==='原空间');await button(dialog('编辑空间'),'取消').click();
  await button(page,'原空间空间更多操作').click();await page.getByRole('menuitem',{name:'删除空间',exact:true}).click();await dialog('删除空间').waitFor();await button(dialog('删除空间'),'取消').click();
  check('overview menu delete cancellation leaves space intact',await page.evaluate(()=>!window.__data.spaces.find(s=>s.id==='space').deletedAt));
  const unclassified=page.locator('.v2-space-unclassified');
  check('overview includes only unclassified execution tasks',await unclassified.locator('.v2-task-row').count()===4&&await unclassified.locator('[data-task-id="unclassified"]').count()===1&&await unclassified.locator('[data-task-id="space-task"]').count()===0);
  await unclassified.locator('[data-task-id="unclassified"]').focus();await page.keyboard.press('Enter');await detail.waitFor();check('overview unclassified task opens real detail',await detail.getByRole('heading',{name:'未分类待开始',exact:true}).count()===1);await page.keyboard.press('Escape');await detail.waitFor({state:'detached'});
  await page.locator('.v2-space-overview-head .v2-space-description').click();
  await page.screenshot({animations:'disabled',path:`${out}/15-space-overview.png`});
  await button(page,'打开空间：原空间').click();await button(page,'列表视图').click();
  check('list has single space title and description toolbar',await page.locator('.v2-header-title').innerText()==='原空间'&&await page.locator('.v2-space-list-toolbar .v2-space-description').innerText()==='原描述');
  check('list uses open sections instead of enclosing cards',await page.locator('.v2-space-list-card').count()===0&&await page.locator('.v2-space-list-scroll').evaluate(el=>getComputedStyle(el).backgroundColor)==='rgba(0, 0, 0, 0)');
  await button(page,'新建分支').click();await dialog('新建分支').waitFor();check('list toolbar opens real branch create');await button(dialog('新建分支'),'取消').click();
  await button(page,'空间设置').click();await dialog('编辑空间').waitFor();check('list settings opens existing editable profile',await dialog('编辑空间').getByRole('textbox',{name:'名称',exact:true}).inputValue()==='原空间');await button(dialog('编辑空间'),'取消').click();
  const group=page.locator('[data-branch-id="branch"]');
  check('branch add task sits in branch heading',await group.locator('.v2-list-branch-head').getByRole('button',{name:'向原分支添加任务',exact:true}).count()===1);
  await button(group,'向原分支添加任务').click();await dialog('添加任务').waitFor();check('branch heading opens existing attach/create flow');await button(dialog('添加任务'),'取消').click();
  await button(group,'收起原分支').click();check('branch collapse hides only its rows',await group.locator('.v2-task-row').count()===0&&await page.locator('[data-task-id="space-task"]').count()===1);await page.keyboard.press('Enter');check('keyboard expands branch again',await group.locator('[data-task-id="branch-task"]').count()===1);
  check('list task relation matches selected space and branch',await group.locator('.v2-task-row-relation').innerText()==='原空间 / 原分支');
  await button(page,'向未分配分支添加任务').click();await dialog('新建任务').waitFor();await dialog('新建任务').getByPlaceholder('任务标题',{exact:true}).fill('未分配入口新任务');await button(dialog('新建任务'),'创建任务').click();await dialog('新建任务').waitFor({state:'detached'});
  check('unassigned header creates task in selected space without branch',await page.evaluate(()=>window.__data.tasks.some(t=>t.title==='未分配入口新任务'&&t.spaceId==='space'&&!t.spaceModuleId)));
  for(const width of [1040,1248,1600]) {await page.setViewportSize({width,height:760});check(`open space list fits ${width}`,await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));}
  await page.setViewportSize({width:1248,height:760});await page.locator('.v2-toast').waitFor({state:'detached'});await page.screenshot({animations:'disabled',path:`${out}/16-space-open-list.png`});
  await button(page,'画布视图').click();check('canvas graph remains available after list workflow',await page.locator('.v2-canvas-root').isVisible()&&await page.locator('.v2-branch-column').count()>0);
  check('no uncaught browser errors',errors.length===0);
  await writeFile(`${out}/space-design-browser-tests.json`,JSON.stringify({results,errors,scope:'Penpot12/13 structure and real mocked store actions; isolated data'},null,2));console.log(JSON.stringify({passed:results.length,errors}));
} catch(error) {await page.screenshot({path:`${out}/space-design-failure.png`});throw error;} finally {await browser.close();}
