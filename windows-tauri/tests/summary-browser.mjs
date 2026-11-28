// Isolated renderer interaction checks; no real data, credentials or model calls.
import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const out = process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0';
await mkdir(out, { recursive:true });
const browser = await chromium.launch({ channel:'chrome',headless:true });
const page = await browser.newPage({ viewport:{width:1248,height:760},timezoneId:'Asia/Shanghai' });
const errors=[]; page.on('pageerror',error=>errors.push(error.message));
await page.addInitScript(() => {
  const now=new Date().toISOString(); const day=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Shanghai'}).format(new Date());
  const task={id:'task1',title:'完成界面设计',note:'用户备注',status:'已完成',priority:'中',noteColor:'paper',owner:'我',start:day,end:day,order:0,parentTaskId:null,stepOrder:0,createdAt:now,updatedAt:now,completedAt:now,version:1,syncStatus:'synced',lastModifiedBy:'windows'};
  window.__data={tasks:[task],spaces:[],spaceModules:[],cycles:[]}; window.__history=[]; window.__requests=[]; window.__key=false; window.__calls=[]; window.__modelMode='valid'; window.__pending=new Map();
  window.__config={endpoint:'https://api.deepseek.com',model:'deepseek-v4-flash'};
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    window.__calls.push({command,args:structuredClone(args)});
    if(command==='load_planner_v2_data')return structuredClone(window.__data);
    if(command==='load_daily_focus_v2')return [];
    if(command==='load_work_activities_v2')return [{taskID:'task1',occurredAt:now,title:task.title,kind:'状态变更',beforeStatus:'推进中',status:'已完成'}];
    if(command==='summary_settings')return {configuration:window.__config,hasKey:window.__key};
    if(command==='summary_save_settings'){window.__config=args.configuration;window.__key=window.__key||!!args.key;if(!window.__key)throw '请填写 API 密钥';return {configuration:window.__config,hasKey:true};}
    if(command==='summary_delete_key'){window.__key=false;return;}
    if(command==='summary_history')return structuredClone(window.__history);
    if(command==='summary_history_add'){if(window.__failHistory)throw '测试磁盘失败';window.__history.unshift(structuredClone(args.entry));return;}
    if(command==='summary_history_edit'){if(window.__failEdit)throw '测试编辑保存失败';window.__history.find(e=>e.id===args.id).saved.text=args.text;return;}
    if(command==='summary_history_delete'){window.__history=window.__history.filter(e=>e.id!==args.id);return;}
    if(command==='summary_completion'){
      window.__requests.push(args);
      if(args.messages.length===1)return 'OK';
      if(window.__modelMode==='delay')return new Promise(resolve=>window.__pending.set(args.requestId,resolve));
      if(window.__modelMode==='invalid')return '{"overview":"编造结果","items":[{"text":"无来源的完成","sourceIDs":["nonexistent"]}]}';
      return '{"overview":"本期完成界面设计。","items":[{"text":"完成界面设计，形成交付。","sourceIDs":["task1"]}]}';
    }
    if(command==='summary_cancel'){window.__pending.get(args.requestId)?.('{"overview":"取消后的迟到结果","items":[{"text":"不得替换原总结","sourceIDs":["task1"]}]}');window.__pending.delete(args.requestId);return;}
    if(command==='desktop_preferences_get')return {closeBehavior:'quit',launchAtLogin:false,restoreWindowFrame:true};
    if(command==='list_backups')return [];
    return null;
  }};
});
const results=[]; const check=(name,value=true)=>{assert.ok(value,name);results.push({name,pass:true});};
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await page.getByRole('button',{name:'数据',exact:true}).click();
  await page.getByRole('button',{name:'查看总结',exact:true}).click();
  await page.getByRole('button',{name:'生成本地摘要',exact:true}).click();
  const editor=page.getByRole('textbox',{name:'工作总结正文',exact:true}); await editor.waitFor();
  check('local summary uses actual completion evidence',(await editor.inputValue()).includes('完成界面设计'));
  check('generation creates version',await page.evaluate(()=>window.__history.length)===1);
  await editor.fill('人工修订：最终交付版本'); await page.waitForFunction(()=>window.__history[0].saved.text==='人工修订：最终交付版本');
  check('editing persists selected version');
  await page.evaluate(()=>window.__failEdit=true); await editor.fill('编辑失败时保留草稿'); await page.getByRole('button',{name:'重试保存',exact:true}).waitFor();
  check('failed edit preserves draft',await editor.inputValue()==='编辑失败时保留草稿');
  await page.evaluate(()=>window.__failEdit=false); await page.getByRole('button',{name:'重试保存',exact:true}).click(); await page.waitForFunction(()=>window.__history[0].saved.text==='编辑失败时保留草稿');
  check('edit retry persists exactly current draft');
  await page.getByRole('button',{name:'重新生成智能总结',exact:true}).click();
  const settings=page.getByRole('dialog',{name:'工作总结模型',exact:true}); await settings.waitFor();
  await settings.getByLabel('API 密钥',{exact:true}).fill('mock-secret-only'); await settings.getByRole('button',{name:'测试连接',exact:true}).click();
  await settings.getByText('连接成功，模型已返回内容。',{exact:true}).waitFor();
  check('test connection sends only test sentence',await page.evaluate(()=>window.__requests[0].messages.length===1&&window.__requests[0].messages[0].content==='仅回复 OK'));
  check('saved key field cleared',await settings.getByLabel('API 密钥',{exact:true}).inputValue()==='');
  await page.screenshot({animations:'disabled',path:`${out}/12-summary-settings.png`});
  await settings.getByRole('button',{name:'关闭',exact:true}).click();
  await page.getByRole('button',{name:'重新生成智能总结',exact:true}).click(); await page.waitForFunction(()=>window.__history.length===2);
  check('smart version preserves earlier edited history',await page.evaluate(()=>window.__history[1].saved.text==='编辑失败时保留草稿'));
  for(const width of [1040,1600]) {
    await page.setViewportSize({width,height:760});
    check(`summary layout stays within ${width}px viewport`,await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&Array.from(document.querySelectorAll('.v2-summary-toolbar,.v2-summary-paper')).every(element=>element.getBoundingClientRect().right<=innerWidth)));
  }
  await page.setViewportSize({width:1248,height:760});
  await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
  check('summary renders exactly one app shell and header',await page.locator('.v2-shell').count()===1&&await page.locator('.v2-header').count()===1&&await page.locator('.v2-brand').count()===1);
  await page.screenshot({animations:'disabled',path:`${out}/10-summary.png`});
  const prior=await editor.inputValue();
  await page.evaluate(()=>window.__modelMode='invalid'); await page.getByRole('button',{name:'重新生成智能总结',exact:true}).click(); await page.getByRole('alert').waitFor();
  check('invalid citations do not replace existing text',await editor.inputValue()===prior&&await page.evaluate(()=>window.__history.length)===2);
  await page.evaluate(()=>window.__modelMode='delay'); await page.getByRole('button',{name:'重新生成智能总结',exact:true}).click(); await page.waitForFunction(()=>window.__pending.size===1); await page.getByRole('button',{name:'取消生成',exact:true}).click(); await page.getByText('生成已取消，原有总结已保留。',{exact:true}).waitFor();
  check('cancel discards delayed model response',await editor.inputValue()===prior&&await page.evaluate(()=>window.__history.length)===2);
  await page.evaluate(()=>window.__modelMode='valid'); await page.getByRole('button',{name:'历史总结',exact:true}).click();
  const history=page.getByRole('dialog',{name:'历史总结',exact:true}); await history.waitFor();
  await history.getByRole('textbox',{name:'搜索历史总结',exact:true}).fill('编辑失败时保留草稿');
  check('history content search selects earlier version',await history.locator('.v2-summary-history-item').count()===1);
  await page.screenshot({animations:'disabled',path:`${out}/11-summary-history.png`});
  await history.getByRole('button',{name:'打开编辑',exact:true}).click(); check('history opens editable persisted version',await editor.inputValue()==='编辑失败时保留草稿');
  await page.getByRole('button',{name:'历史总结',exact:true}).click(); await history.getByRole('button',{name:'删除版本',exact:true}).click(); await page.getByRole('button',{name:'删除这一版本',exact:true}).click(); await page.waitForFunction(()=>window.__history.length===1);
  check('delete only removes chosen version'); await history.getByRole('button',{name:'关闭',exact:true}).click();
  await page.getByRole('button',{name:'重新生成智能总结',exact:true}).click(); await page.waitForFunction(()=>window.__history.length===2);
  await page.evaluate(()=>window.__modelMode='delay'); await page.getByRole('button',{name:'重新生成智能总结',exact:true}).click(); await page.waitForFunction(()=>window.__pending.size===1); await page.getByRole('button',{name:'今日',exact:true}).click(); await page.waitForFunction(()=>window.__pending.size===0);
  check('navigation cancels generation without adding history',await page.evaluate(()=>window.__history.length)===2);
  check('no plaintext key stored in localStorage',await page.evaluate(()=>!JSON.stringify(localStorage).includes('mock-secret-only')));
  check('no uncaught browser errors',errors.length===0);
  await writeFile(`${out}/summary-browser-tests.json`,JSON.stringify({results,errors,scope:'Isolated renderer mocks; no model billing or native credential access'},null,2)); console.log(JSON.stringify({passed:results.length,errors}));
} finally { await browser.close(); }
