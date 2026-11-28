// Renderer contracts only: all data, credential state and native commands are fixtures.
import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const out = process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0';
await mkdir(out, { recursive:true });
const browser = await chromium.launch({ channel:'chrome', headless:true });
const page = await browser.newPage({ viewport:{width:1248,height:760}, timezoneId:'Asia/Shanghai' });
const errors=[]; page.on('pageerror',error=>errors.push(error.message));
await page.addInitScript(() => {
  localStorage.setItem('seqra.v2.autoBackup','false');
  localStorage.setItem('seqra.v2.backupRetention','14');
  const task = title => ({ id:'fixture-task',title,note:'虚构测试记录',status:'待开始',priority:'中',noteColor:'paper',owner:'我',start:'2026-10-15',end:'2026-10-20',order:0,parentTaskId:null,stepOrder:0,createdAt:'2026-10-14T04:00:00Z',updatedAt:'2026-10-14T04:00:00Z',version:1,syncStatus:'synced',lastModifiedBy:'windows' });
  const backup = (name,date,size=163840) => ({fileName:name,path:`C:\\Fixture\\backups\\${name}`,createdAt:date,fileSize:size});
  window.__calls=[]; window.__data={tasks:[task('恢复前的虚构任务')],spaces:[],spaceModules:[],cycles:[]};
  window.__backupRows=[backup('seqra-v2-2026-10-14-manual.db','2026-10-14T04:00:00Z'),backup('seqra-v2-2026-10-13-daily.db','2026-10-13T01:30:00Z'),backup('legacy-planner.db','2026-10-12T01:00:00Z')];
  window.__config={endpoint:'https://api.deepseek.com',model:'deepseek-v4-flash'};
  // This map represents native vault state; the renderer never receives the values.
  window.__vault=new Map([['https://api.deepseek.com','fixture-existing-deepseek-key']]);
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    window.__calls.push({command,args:structuredClone(args)});
    if(command==='load_planner_v2_data')return structuredClone(window.__data);
    if(command==='save_planner_v2_data'){window.__data=structuredClone(args.data);return;}
    if(command==='load_daily_focus_v2'||command==='load_daily_focus_all_v2')return [];
    if(command==='load_desktop_preferences')return {launchAtLogin:false,closeAction:'hide',restoreWindowState:true};
    if(command==='summary_settings')return {configuration:structuredClone(window.__config),hasKey:window.__vault.has(window.__config.endpoint)};
    if(command==='summary_save_settings'){
      if(args.key)window.__vault.set(args.configuration.endpoint,args.key);
      if(!window.__vault.has(args.configuration.endpoint))throw '请填写 API 密钥';
      window.__config=structuredClone(args.configuration);
      return {configuration:structuredClone(window.__config),hasKey:true};
    }
    if(command==='summary_completion')return 'OK';
    if(command==='list_backups'){if(window.__failList)throw '测试：无法读取备份目录';return structuredClone(window.__backupRows);}
    if(command==='create_manual_backup'){
      if(window.__delayBackup)await new Promise(resolve=>{window.__finishBackup=resolve;});
      window.__backupRows.unshift(backup('seqra-v2-2026-10-15-manual.db','2026-10-15T04:00:00Z',196608));return;
    }
    if(command==='restore_v2_backup'){
      if(window.__failRestore)throw '测试：备份校验失败，原数据保留';
      window.__data={tasks:[task('恢复后的虚构任务')],spaces:[],spaceModules:[],cycles:[]};return;
    }
    if(command==='lan_server_status')return {running:false};
    return null;
  }};
});
const results=[];
const check=(name,value=true)=>{assert.ok(value,name);results.push({name,pass:true});};
const calls=command=>page.evaluate(command=>window.__calls.filter(call=>call.command===command),command);
const settlePaint=()=>page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
const captureWidths=async(base,selector)=>{
  for(const width of [1040,1248]){
    await page.setViewportSize({width,height:760}); await settlePaint();
    check(`${base} fits ${width}px`,await page.evaluate(selector=>document.documentElement.scrollWidth<=innerWidth&&Array.from(document.querySelectorAll(selector)).every(element=>{const rect=element.getBoundingClientRect();return rect.left>=0&&rect.right<=innerWidth;}),selector));
    await page.screenshot({animations:'disabled',path:`${out}/${base}${width===1248?'':`-${width}`}.png`});
  }
};
try{
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await page.getByRole('button',{name:'设置',exact:true}).click();
  await page.getByRole('tab',{name:'总结模型',exact:true}).click();
  const endpoint=page.getByLabel('API 基础地址',{exact:true});
  const model=page.getByLabel('模型名称',{exact:true});
  const key=page.getByLabel('API 密钥',{exact:true});
  const save=page.getByRole('button',{name:'保存设置',exact:true});
  const provider=page.getByRole('group',{name:'接口模板',exact:true});
  await save.waitFor(); await page.waitForFunction(()=>!document.querySelector('.v2-summary-settings fieldset').disabled);
  check('DeepSeek template restores canonical endpoint and native key status',await endpoint.inputValue()==='https://api.deepseek.com'&&await provider.getByRole('button',{name:'DeepSeek',exact:true}).getAttribute('aria-pressed')==='true'&&(await key.getAttribute('placeholder')).startsWith('已保存'));
  check('secret field is masked and saved native secret is not returned',await key.getAttribute('type')==='password'&&await key.inputValue()===''&&!((await page.locator('body').innerText()).includes('fixture-existing-deepseek-key')));
  check('settings header omits search and new-task actions',await page.locator('.v2-header input').count()===0&&await page.locator('.v2-header').getByRole('button',{name:'新建任务',exact:true}).count()===0);
  await key.fill('fixture-unsaved-key'); await provider.getByRole('button',{name:'OpenAI',exact:true}).click();
  check('OpenAI selection resets endpoint, model and prior unsaved secret',await endpoint.inputValue()==='https://api.openai.com/v1'&&await model.inputValue()===''&&await key.inputValue()==='');
  await model.fill('fixture-openai-model'); await key.fill('fixture-openai-key'); await save.click();
  await page.getByText('设置已保存，密钥已存入 Windows 凭据管理器。',{exact:true}).waitFor();
  const openai=(await calls('summary_save_settings')).at(-1);
  check('OpenAI save uses selected endpoint and model and clears input',openai.args.configuration.endpoint==='https://api.openai.com/v1'&&openai.args.configuration.model==='fixture-openai-model'&&openai.args.key==='fixture-openai-key'&&await key.inputValue()==='');
  await provider.getByRole('button',{name:'自定义',exact:true}).click();
  check('custom template starts with explicit blank endpoint and model',await endpoint.inputValue()===''&&await model.inputValue()===''&&await key.inputValue()==='');
  await endpoint.fill('https://model.fixture.invalid/v1'); await model.fill('fixture-custom-model'); await key.fill('fixture-custom-key');
  await page.getByRole('button',{name:'测试连接',exact:true}).click();
  await page.getByText('连接成功，模型已返回内容。',{exact:true}).waitFor();
  const custom=(await calls('summary_save_settings')).at(-1); const completion=(await calls('summary_completion')).at(-1);
  check('custom endpoint and model reach native save unchanged',custom.args.configuration.endpoint==='https://model.fixture.invalid/v1'&&custom.args.configuration.model==='fixture-custom-model'&&custom.args.key==='fixture-custom-key');
  check('connection test sends only its fixed sentence without task data',completion.args.messages.length===1&&completion.args.messages[0].content==='仅回复 OK');
  await page.getByRole('tab',{name:'数据与关于',exact:true}).click(); await page.getByRole('tab',{name:'总结模型',exact:true}).click();
  await page.waitForFunction(()=>!document.querySelector('.v2-summary-settings fieldset').disabled);
  check('reopening model page restores custom configuration but no plaintext secret',await endpoint.inputValue()==='https://model.fixture.invalid/v1'&&await model.inputValue()==='fixture-custom-model'&&await key.inputValue()===''&&await provider.getByRole('button',{name:'自定义',exact:true}).getAttribute('aria-pressed')==='true');
  await provider.getByRole('button',{name:'DeepSeek',exact:true}).click(); await save.click();
  await page.getByText('设置已保存，密钥已存入 Windows 凭据管理器。',{exact:true}).waitFor();
  check('blank key retains only the selected endpoint credential',await page.evaluate(()=>window.__config.endpoint==='https://api.deepseek.com'&&window.__calls.filter(call=>call.command==='summary_save_settings').at(-1).args.key===null&&window.__vault.get('https://api.deepseek.com')==='fixture-existing-deepseek-key'&&window.__vault.get('https://api.openai.com/v1')==='fixture-openai-key'&&window.__vault.get('https://model.fixture.invalid/v1')==='fixture-custom-key'));
  check('model credentials are absent from browser persistent storage',await page.evaluate(()=>![localStorage,sessionStorage].some(storage=>Object.values(storage).some(value=>/fixture-(?:existing-deepseek|openai|custom|unsaved)-key/.test(value)))));
  await page.getByRole('tab',{name:'数据与关于',exact:true}).click(); await page.getByRole('tab',{name:'总结模型',exact:true}).click();
  await page.waitForFunction(()=>!document.querySelector('.v2-summary-settings fieldset').disabled);
  check('model and secret fields use the approved two-column row',await page.evaluate(()=>{const fields=[...document.querySelectorAll('.v2-summary-credentials label')].map(element=>element.getBoundingClientRect());return fields.length===2&&Math.abs(fields[0].top-fields[1].top)<2&&fields[0].right<=fields[1].left;}));
  await captureWidths('16-model-settings-page','.v2-summary-settings,.v2-summary-provider,.v2-summary-credentials,.v2-summary-settings-actions');

  await page.getByRole('tab',{name:'数据与关于',exact:true}).click(); await page.locator('.v2-backup-row').first().waitFor();
  check('backup list filters legacy entries and shows latest timestamp',await page.locator('.v2-backup-row').count()===2&&await page.getByText('最近备份：2026/10/14 12:00:00',{exact:true}).count()===1);
  await page.getByRole('button',{name:'数据目录',exact:true}).click(); await page.getByRole('button',{name:'备份目录',exact:true}).click();
  check('directory buttons send distinct native destinations',JSON.stringify((await calls('open_seqra_data_directory')).map(call=>call.args.kind))===JSON.stringify(['data','backups']));
  const retention=page.getByRole('spinbutton',{name:'保留备份数量',exact:true});
  const decrease=page.getByRole('button',{name:'减少备份数量',exact:true}); const increase=page.getByRole('button',{name:'增加备份数量',exact:true});
  await retention.fill('1'); check('retention lower boundary disables decrement',await decrease.isDisabled());
  await retention.fill('60'); check('retention upper boundary disables increment',await increase.isDisabled());
  await retention.fill('7'); await increase.click(); await decrease.click();
  check('stepper persists its actual value',await retention.inputValue()==='7'&&await page.evaluate(()=>localStorage.getItem('seqra.v2.backupRetention'))==='7');
  await page.evaluate(()=>window.__delayBackup=true);
  await page.getByRole('button',{name:'立即备份',exact:true}).click(); await page.waitForFunction(()=>typeof window.__finishBackup==='function');
  check('manual backup sends selected retention and disables concurrent actions',(await calls('create_manual_backup')).at(-1).args.retention===7&&await retention.isDisabled()&&await page.getByRole('button',{name:'恢复',exact:true}).first().isDisabled());
  await page.evaluate(()=>{window.__delayBackup=false;window.__finishBackup();});
  await page.getByText('已创建备份',{exact:true}).waitFor(); await page.waitForFunction(()=>document.querySelectorAll('.v2-backup-row').length===3);
  check('successful backup refreshes list and recent backup timestamp',await page.getByText('最近备份：2026/10/15 12:00:00',{exact:true}).count()===1);
  await increase.click(); await page.getByRole('checkbox',{name:'自动每日备份',exact:true}).check();
  await page.waitForFunction(()=>window.__calls.some(call=>call.command==='run_daily_backup_if_needed'));
  check('enabling daily backup passes current retention',(await calls('run_daily_backup_if_needed')).at(-1).args.retention===8);
  await page.getByRole('checkbox',{name:'自动每日备份',exact:true}).uncheck();
  const firstRestore=()=>page.locator('.v2-backup-row').first().getByRole('button',{name:'恢复',exact:true});
  await firstRestore().click(); const confirm=page.getByRole('dialog',{name:'恢复备份',exact:true}); await confirm.waitFor();
  await confirm.getByRole('button',{name:'取消',exact:true}).click();
  check('canceling restore never invokes native restore',(await calls('restore_v2_backup')).length===0);
  await page.evaluate(()=>window.__failRestore=true); await firstRestore().click(); await confirm.getByRole('button',{name:'恢复备份',exact:true}).click();
  await page.getByText('恢复失败: 测试：备份校验失败，原数据保留',{exact:true}).waitFor();
  check('failed restore preserves data and re-enables retry',await page.evaluate(()=>window.__data.tasks[0].title==='恢复前的虚构任务')&&await firstRestore().isEnabled());
  await page.evaluate(()=>window.__failRestore=false); await firstRestore().click(); await confirm.getByRole('button',{name:'恢复备份',exact:true}).click();
  await page.getByText('已恢复备份',{exact:true}).waitFor();
  check('restore retry sends the chosen backup path',(await calls('restore_v2_backup')).length===2&&(await calls('restore_v2_backup')).every(call=>call.args.backupPath==='C:\\Fixture\\backups\\seqra-v2-2026-10-15-manual.db'));
  await page.getByRole('button',{name:'任务',exact:true}).click(); await page.getByText('恢复后的虚构任务',{exact:true}).waitFor();
  check('returning to tasks renders reloaded backup data',await page.getByText('恢复前的虚构任务',{exact:true}).count()===0);
  await page.getByRole('button',{name:'设置',exact:true}).click(); await page.evaluate(()=>window.__failList=true); await page.getByRole('tab',{name:'数据与关于',exact:true}).click();
  await page.getByRole('alert').filter({hasText:'无法读取备份列表'}).waitFor();
  await page.evaluate(()=>window.__failList=false); await page.getByRole('button',{name:'重试',exact:true}).click(); await page.locator('.v2-backup-row').first().waitFor();
  check('backup-list failure can retry without leaving settings',await page.getByRole('alert').filter({hasText:'无法读取备份列表'}).count()===0&&await retention.inputValue()==='8');
  await page.locator('.v2-toast').waitFor({state:'detached',timeout:10000});
  await captureWidths('17-backup-settings','.v2-settings-data,.v2-retention-stepper,.v2-backup-row');
  check('no uncaught browser errors',errors.length===0);
  await writeFile(`${out}/model-backup-settings-tests.json`,JSON.stringify({results,errors,scope:'Isolated browser fixtures; native credential vault, filesystem explorer and SQLite restoration are mocked; no user data or paid model requests'},null,2));
  console.log(JSON.stringify({passed:results.length,errors}));
}finally{await browser.close();}
