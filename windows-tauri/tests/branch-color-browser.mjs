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
  ],spaces:[{...meta,id:'space',name:'原空间',description:'原描述',color:'#34C08B',icon:'house'},{...meta,id:'other-space',name:'其他空间',description:'',color:'#F5A623',icon:'rocket'}],spaceModules:[{...meta,id:'branch',spaceId:'space',name:'原分支',sortOrder:10},{...meta,id:'branch-two',spaceId:'space',name:'第二分支',sortOrder:20}],cycles:[]};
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
const picker=page.getByRole('dialog',{name:'分支颜色',exact:true});
const openColor=async name=>{await button(page,`${name}更多操作`).click();await page.getByRole('menuitem',{name:'分支颜色…',exact:true}).click();await picker.waitFor();};
const closeColor=async()=>{await page.keyboard.press('Escape');await picker.waitFor({state:'detached'});};
const canvasColor=name=>page.locator('.v2-branch-column').filter({has:button(page,`${name}更多操作`)}).locator('.v2-branch-head-bar').evaluate(el=>getComputedStyle(el).backgroundColor);
const listColor=name=>page.locator('.v2-list-branch-head').filter({has:button(page,`${name}更多操作`)}).locator('.v2-dot').evaluate(el=>getComputedStyle(el).backgroundColor);
const saved=()=>page.evaluate(()=>JSON.parse(localStorage.getItem('seqra.appearance.branchColors.v1')||'{}'));
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await button(page,'我的空间').click();await page.locator('.v2-space-card').filter({hasText:'原空间'}).click();
  check('automatic canvas colors match Mac first two presets',await canvasColor('原分支')==='rgb(158, 75, 46)'&&await canvasColor('第二分支')==='rgb(130, 99, 35)');
  await openColor('原分支');
  check('picker exposes six named Mac choices',JSON.stringify(await picker.locator('.v2-branch-color-option').allTextContents())===JSON.stringify(['陶橙','麦金','苔绿','雾蓝','灰紫','豆沙']));
  await button(picker,'苔绿').focus();await page.keyboard.press('Space');
  check('keyboard selection applies and persists stable branch ID',await canvasColor('原分支')==='rgb(66, 109, 93)'&&(await saved()).branch==='sage'&&await button(picker,'苔绿').getAttribute('aria-pressed')==='true');
  const before=await saved();await page.evaluate(()=>{window.__setItem=Storage.prototype.setItem;Storage.prototype.setItem=function(key,value){if(key==='seqra.appearance.branchColors.v1')throw new DOMException('Simulated quota','QuotaExceededError');return window.__setItem.call(this,key,value);};});
  await button(picker,'雾蓝').click();
  check('failed preference write preserves selected color and reports error',await button(picker,'苔绿').getAttribute('aria-pressed')==='true'&&JSON.stringify(await saved())===JSON.stringify(before)&&await page.getByText('分支颜色保存失败，请重试',{exact:true}).isVisible());
  await page.evaluate(()=>Storage.prototype.setItem=window.__setItem);
  await closeColor();
  check('color dialog Escape restores source branch menu focus',await button(page,'原分支更多操作').evaluate(el=>el===document.activeElement));
  await openColor('第二分支');await button(picker,'豆沙').click();await closeColor();
  check('independent branches keep their own selections',(await saved()).branch==='sage'&&(await saved())['branch-two']==='rose');
  await button(page,'列表视图').click();
  check('list uses same saved colors as canvas',await listColor('原分支')==='rgb(66, 109, 93)'&&await listColor('第二分支')==='rgb(147, 93, 105)');
  await openColor('原分支');check('list menu reopens current selection',await button(picker,'苔绿').getAttribute('aria-pressed')==='true');
  await closeColor();
  await button(page,'原分支更多操作').click();await page.getByRole('menuitem',{name:'重命名分支',exact:true}).click();
  const rename=page.getByRole('dialog',{name:'重命名分支',exact:true});await rename.getByRole('textbox').fill('已重命名');await button(rename,'保存').click();await rename.waitFor({state:'detached'});
  check('rename retains stable ID color',await listColor('已重命名')==='rgb(66, 109, 93)');
  await page.reload();await button(page,'我的空间').click();await page.locator('.v2-space-card').filter({hasText:'原空间'}).click();
  await button(page,'画布视图').click();
  check('page reload restores saved preferences',await canvasColor('原分支')==='rgb(66, 109, 93)'&&await canvasColor('第二分支')==='rgb(147, 93, 105)');
  await button(page,'设置').click();await button(page,'夜青').click();await button(page,'原空间').click();
  check('dark theme uses Mac dark counterparts',await canvasColor('原分支')==='rgb(155, 197, 174)'&&await canvasColor('第二分支')==='rgb(215, 166, 178)');
  await openColor('原分支');await button(picker,'恢复自动配色').click();
  check('restore automatic removes only target override',!(await saved()).branch&&(await saved())['branch-two']==='rose');
  check('restored automatic obeys current dark palette',await canvasColor('原分支')==='rgb(229, 170, 141)'&&await picker.locator('[aria-pressed="true"]').count()===0);
  await closeColor();await button(page,'设置').click();await button(page,'米纸').click();await button(page,'原空间').click();await openColor('第二分支');
  await page.setViewportSize({width:1040,height:760});
  check('color picker fits supported 1040 viewport',await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  await page.getByText('分支颜色保存失败，请重试',{exact:true}).waitFor({state:'detached'});
  await page.screenshot({animations:'disabled',path:`${out}/14-branch-colors.png`});
  check('appearance selections do not issue task or branch database writes',await page.evaluate(()=>window.__calls.filter(c=>c.command==='save_planner_v2_data').length)===0);
  await closeColor();await page.evaluate(()=>localStorage.setItem('seqra.appearance.branchColors.v1','{bad'));await page.reload();await button(page,'我的空间').click();await page.locator('.v2-space-card').filter({hasText:'原空间'}).click();
  check('corrupt preferences safely restore automatic palette',await canvasColor('原分支')==='rgb(158, 75, 46)'&&await canvasColor('第二分支')==='rgb(130, 99, 35)');
  check('no uncaught browser errors',errors.length===0);
  await writeFile(`${out}/branch-color-browser-tests.json`,JSON.stringify({results,errors,scope:'Isolated Tauri mock; actual browser localStorage persistence and failure injection; no user data'},null,2));
  console.log(JSON.stringify({passed:results.length,errors}));
} catch(error) {await page.screenshot({path:`${out}/branch-color-failure.png`});throw error;} finally {await browser.close();}
