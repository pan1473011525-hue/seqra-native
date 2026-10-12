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
const sheet=name=>page.getByRole('dialog',{name,exact:true}),button=(scope,name)=>scope.getByRole('button',{name,exact:true}),textbox=(scope,name)=>scope.getByRole('textbox',{name,exact:true});
const saveCount=()=>page.evaluate(()=>window.__calls.filter(c=>c.command==='save_planner_v2_data').length);
const twice=button=>button.evaluate(el=>{el.click();el.click();});
const failedSave=async(dialog,save,name)=>{
  await page.evaluate(()=>window.__failSave=true);const before=await saveCount();await twice(save);
  await page.waitForFunction(before=>window.__calls.filter(c=>c.command==='save_planner_v2_data').length>before&&window.__pending===0,before);
  await save.waitFor({state:'visible'});check(`${name}: failed save retains dialog`,await dialog.isVisible());check(`${name}: double submit writes once`,await saveCount()===before+1);
  await page.evaluate(()=>window.__failSave=false);
};
const menu=async(name)=>{await button(page,'空间更多操作').click();await page.getByRole('menuitem',{name,exact:true}).click();};
try{
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await button(page,'任务').click();await button(page,'长期未更新').click();
  check('stale review includes local midnight minus 1ms',await page.locator('[data-task-id="stale"]').count()===1);
  check('stale review excludes local midnight plus 1min UTC timestamp',await page.locator('[data-task-id="fresh"]').count()===0);
  await button(page,'我的空间').click();const original=page.locator('.v2-space-card').filter({hasText:'原空间'});
  check('overview uses canonical Mac icon',await original.locator('svg.lucide-house').count()===1);
  check('overview uses saved color',await original.locator('.v2-space-icon').evaluate(el=>getComputedStyle(el).color)==='rgb(52, 192, 139)');
  check('legacy Windows icon preserved',await page.locator('.v2-space-card').filter({hasText:'其他空间'}).locator('svg.lucide-rocket').count()===1);
  await button(page.locator('.v2-space-overview-head'),'新建空间').click();const create=sheet('新建空间');await textbox(create,'名称').fill('新建空间草稿');await textbox(create,'描述').fill('保留描述');await create.getByTitle('相机',{exact:true}).click();await create.getByTitle('#4C8DFF',{exact:true}).click();
  check('picker has Mac 20 icons',await create.locator('.v2-space-icon-option').count()===20);
  await failedSave(create,button(create,'创建空间'),'create space');check('create draft retained',await textbox(create,'名称').inputValue()==='新建空间草稿'&&await create.getByTitle('相机',{exact:true}).getAttribute('aria-pressed')==='true');
  const beforeCreate=await saveCount();await twice(button(create,'创建空间'));await create.waitFor({state:'detached'});
  check('retry creates one complete space',await saveCount()===beforeCreate+1&&await page.evaluate(()=>window.__data.spaces.filter(s=>s.name==='新建空间草稿'&&s.description==='保留描述'&&s.icon==='camera'&&s.color==='#4C8DFF').length)===1);
  await button(page,'空间').click();await original.click();check('canvas uses saved icon',await page.locator('.v2-canvas-root svg.lucide-house').count()===1);
  await menu('编辑空间');const edit=sheet('编辑空间');await textbox(edit,'名称').fill('修改空间');await textbox(edit,'描述').fill('完整的新描述');await edit.getByTitle('视频',{exact:true}).click();await edit.getByTitle('#F2635B',{exact:true}).click();
  await failedSave(edit,button(edit,'保存修改'),'edit space');
  check('failed edit leaves persisted profile intact',await page.evaluate(()=>{const s=window.__data.spaces.find(s=>s.id==='space');return s.name==='原空间'&&s.description==='原描述'&&s.color==='#34C08B'&&s.icon==='house';}));
  check('edit draft retained',await textbox(edit,'名称').inputValue()==='修改空间'&&await textbox(edit,'描述').inputValue()==='完整的新描述'&&await edit.getByTitle('视频',{exact:true}).getAttribute('aria-pressed')==='true');
  const beforeEdit=await saveCount();await twice(button(edit,'保存修改'));await edit.waitFor({state:'detached'});
  check('edit is one atomic write',await saveCount()===beforeEdit+1&&await page.evaluate(()=>{const s=window.__data.spaces.find(s=>s.id==='space');return s.name==='修改空间'&&s.description==='完整的新描述'&&s.color==='#F2635B'&&s.icon==='video';}));
  await page.keyboard.press('Control+z');await page.waitForFunction(()=>window.__data.spaces.find(s=>s.id==='space').name==='原空间');check('one undo restores all profile fields',await page.evaluate(()=>{const s=window.__data.spaces.find(s=>s.id==='space');return s.description==='原描述'&&s.color==='#34C08B'&&s.icon==='house';}));
  await page.keyboard.press('Control+y');await page.waitForFunction(()=>window.__data.spaces.find(s=>s.id==='space').name==='修改空间');
  await menu('重命名空间');const rename=sheet('重命名空间');await rename.getByRole('textbox').fill('再命名空间');await failedSave(rename,button(rename,'保存'),'rename space');check('rename draft retained',await rename.getByRole('textbox').inputValue()==='再命名空间');await button(rename,'保存').click();await rename.waitFor({state:'detached'});
  await button(page,'添加分支').click();const branch=sheet('新建分支');await branch.getByRole('textbox').fill('新分支草稿');await failedSave(branch,button(branch,'创建'),'create branch');check('branch draft retained',await branch.getByRole('textbox').inputValue()==='新分支草稿');await twice(button(branch,'创建'));await branch.waitFor({state:'detached'});check('branch retry creates one',await page.evaluate(()=>window.__data.spaceModules.filter(b=>b.name==='新分支草稿').length)===1);
  await button(page,'原分支更多操作').click();await page.getByRole('menuitem',{name:'重命名分支',exact:true}).click();const renameBranch=sheet('重命名分支');await renameBranch.getByRole('textbox').fill('修改分支');await failedSave(renameBranch,button(renameBranch,'保存'),'rename branch');await button(renameBranch,'保存').click();await renameBranch.waitFor({state:'detached'});
  const column=page.locator('.v2-branch-column').filter({has:button(page,'修改分支更多操作')});await button(column,'＋ 添加任务').click();const add=sheet('添加任务');
  check('picker matches Mac unclassified-only incl completed sorted order',JSON.stringify(await add.locator('.v2-pick-title').allTextContents())===JSON.stringify(['未分类已完成','未分类待开始','本地零点前更新','本地零点后更新']));
  await add.getByRole('button',{name:/未分类已完成/}).click();await failedSave(add,button(add,'挂入分支（1）'),'attach task');
  check('failed attach retains selected task',await add.getByRole('button',{name:/未分类已完成/}).getAttribute('aria-pressed')==='true');check('failed attach leaves ownership intact',await page.evaluate(()=>!window.__data.tasks.find(t=>t.id==='unclassified-done').spaceId));
  await button(add,'挂入分支（1）').click();await add.waitFor({state:'detached'});check('retry attaches selected only',await page.evaluate(()=>window.__data.tasks.find(t=>t.id==='unclassified-done').spaceModuleId==='branch'&&window.__data.tasks.find(t=>t.id==='other-task').spaceId==='other-space'));
  await button(column,'＋ 添加任务').click();await button(add,'新建任务').click();await textbox(add,'标题').fill('分支新任务草稿');await textbox(add,'备注').fill('分支说明');await failedSave(add,button(add,'创建任务'),'branch quick create');check('failed quick create retains title/note',await textbox(add,'标题').inputValue()==='分支新任务草稿'&&await textbox(add,'备注').inputValue()==='分支说明');
  await page.evaluate(()=>window.__delay=350);await twice(button(add,'创建任务'));await page.keyboard.press('Escape');check('pending save blocks dismissal',await add.isVisible());await add.waitFor({state:'detached'});check('quick create same-day default, correct branch, no duplicate',await page.evaluate(()=>{const tasks=window.__data.tasks.filter(t=>t.title==='分支新任务草稿');return tasks.length===1&&tasks[0].start===tasks[0].end&&tasks[0].spaceModuleId==='branch'&&tasks[0].note==='分支说明';}));
  const card=page.locator('.v2-mini-card[data-task-id="branch-task"]');await card.focus();await page.keyboard.press('Enter');const detail=sheet('任务详情');await detail.waitFor();check('canvas Enter opens detail');const transform=await page.locator('.v2-canvas').getAttribute('style');await page.keyboard.press('Control+-');check('dialog blocks background zoom',await page.locator('.v2-canvas').getAttribute('style')===transform);await page.keyboard.press('Escape');await detail.waitFor({state:'detached'});check('detail returns focus to canvas task',await card.evaluate(el=>el===document.activeElement));
  await page.keyboard.press('Shift+F10');await page.getByRole('menuitem',{name:'设为今日重点',exact:true}).click();await page.waitForFunction(()=>Object.values(window.__focus).some(ids=>ids.includes('branch-task')));check('canvas keyboard menu toggles focus');
  await card.click({button:'right'});await page.getByRole('menuitem',{name:'移到回收站',exact:true}).click();const trash=sheet('移到回收站');await trash.waitFor();await button(trash,'取消').click();check('cancel trash preserves task',await page.evaluate(()=>!window.__data.tasks.find(t=>t.id==='branch-task').deletedAt));
  await button(page,'列表视图').click();check('list uses saved space name and description',await page.locator('.v2-header-title').innerText()==='再命名空间'&&await page.locator('.v2-space-list-toolbar .v2-space-description').innerText()==='完整的新描述');
  await page.locator('.v2-task-row[data-task-id="branch-task"]').click({button:'right'});await page.getByRole('menuitem',{name:'取消今日重点',exact:true}).click();await page.waitForFunction(()=>!Object.values(window.__focus).some(ids=>ids.includes('branch-task')));check('list task menu shares focus state');
  await page.locator('.v2-task-row[data-task-id="space-task"]').click({button:'right'});await page.getByRole('menuitem',{name:'移到回收站',exact:true}).click();await button(trash,'移到回收站').click();await page.waitForFunction(()=>!!window.__data.tasks.find(t=>t.id==='space-task').deletedAt);check('unassigned list task menu trashes task');
  check('Chinese branch labels stay on one line',await page.locator('.v2-list-branch-name').evaluateAll(els=>els.every(el=>el.getBoundingClientRect().height<30)));await page.screenshot({animations:'disabled',path:`${out}/space-parity-list.png`});await button(page,'画布视图').click();await page.screenshot({animations:'disabled',path:`${out}/space-parity-canvas.png`});check('no uncaught browser errors',errors.length===0);
  await writeFile(`${out}/space-parity-browser-tests.json`,JSON.stringify({results,errors,scope:'In-memory Tauri mock; Asia/Shanghai timezone; no user data'},null,2));console.log(JSON.stringify({passed:results.length,errors}));
}catch(error){await page.screenshot({path:`${out}/space-parity-failure.png`});await writeFile(`${out}/space-parity-browser-tests.json`,JSON.stringify({results,errors,failure:String(error)},null,2));throw error;}finally{await browser.close();}
