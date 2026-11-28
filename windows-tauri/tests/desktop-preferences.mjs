// Isolated UI contract: verifies persisted native settings and failed-save rollback.
import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const out = process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0';
await mkdir(out, {recursive:true});
const browser = await chromium.launch({channel:'chrome',headless:true});
const page = await browser.newPage({viewport:{width:1248,height:760}});
const errors=[]; page.on('pageerror',error=>errors.push(error.message));
await page.addInitScript(()=>{
  window.__desktopPrefs={launchAtLogin:false,closeAction:'hide',restoreWindowState:true};
  window.__desktopSaves=[];
  window.__TAURI_INTERNALS__={invoke:async(command,args={})=>{
    if(command==='load_planner_v2_data') return {tasks:[],spaces:[],spaceModules:[],cycles:[]};
    if(command==='load_daily_focus_v2'||command==='load_daily_focus_all_v2'||command==='list_backups') return [];
    if(command==='load_desktop_preferences') return structuredClone(window.__desktopPrefs);
    if(command==='save_desktop_preferences') {
      if(window.__failDesktop) throw '测试：Windows 拒绝更改设置';
      window.__desktopPrefs=structuredClone(args.preferences);
      window.__desktopSaves.push(structuredClone(args.preferences));
      return structuredClone(window.__desktopPrefs);
    }
    return null;
  }};
});
const results=[];
const check=(name,value)=>{assert.ok(value,name);results.push({name,pass:true});};
try {
  await page.goto(process.env.SEQRA_TEST_URL||'http://127.0.0.1:1420');
  await page.getByRole('button',{name:'设置',exact:true}).click();
  const startup=page.getByRole('checkbox',{name:'开机自启动',exact:true});
  await page.waitForFunction(()=>!document.querySelector('input[aria-label="开机自启动"]').disabled);
  check('startup defaults disabled',!(await startup.isChecked()));
  check('window restoration defaults enabled',await page.getByRole('checkbox',{name:'恢复窗口位置'}).isChecked());
  check('close defaults hidden in tray',await page.getByRole('button',{name:'隐藏窗口',exact:true}).getAttribute('aria-pressed')==='true');
  await startup.check();
  await page.waitForFunction(()=>window.__desktopPrefs.launchAtLogin);
  await page.getByRole('button',{name:'退出应用',exact:true}).click();
  await page.waitForFunction(()=>window.__desktopPrefs.closeAction==='quit');
  await page.getByRole('checkbox',{name:'恢复窗口位置'}).uncheck();
  await page.waitForFunction(()=>!window.__desktopPrefs.restoreWindowState);
  check('native preference changes persist together',await page.evaluate(()=>window.__desktopPrefs.launchAtLogin&&window.__desktopPrefs.closeAction==='quit'&&!window.__desktopPrefs.restoreWindowState));
  await page.evaluate(()=>window.__failDesktop=true);
  await startup.click();
  await page.getByRole('alert').waitFor();
  check('rejected native write preserves enabled setting',await startup.isChecked()&&await page.evaluate(()=>window.__desktopPrefs.launchAtLogin));
  await page.evaluate(()=>window.__failDesktop=false);
  await startup.uncheck();
  await page.waitForFunction(()=>!window.__desktopPrefs.launchAtLogin);
  await page.getByRole('checkbox',{name:'减弱动效'}).check();
  check('reduced motion affects live document and persists',await page.evaluate(()=>document.documentElement.dataset.reduceMotion==='true'&&localStorage.getItem('seqra.v2.reduceMotion')==='true'));
  await page.getByRole('tab',{name:'数据与关于',exact:true}).click();
  await page.getByRole('tab',{name:'外观与通用',exact:true}).click();
  await page.waitForFunction(()=>!document.querySelector('input[aria-label="开机自启动"]').disabled);
  check('reopened settings reload native truth',!(await startup.isChecked())&&await page.getByRole('button',{name:'退出应用',exact:true}).getAttribute('aria-pressed')==='true');
  check('approved six themes exposed',await page.locator('.v2-preset-card').count()===6);
  check('all four approved settings categories available',await page.getByRole('tab').count()===4);
  for(const width of [1040,1248]) {
    await page.setViewportSize({width,height:760});
    check(`settings no overflow at ${width}`,await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  }
  await page.locator('.v2-toast').waitFor({state:'detached',timeout:10000});
  await page.screenshot({animations:'disabled',path:`${out}/10-desktop-settings.png`});
  check('no uncaught UI errors',errors.length===0);
  await writeFile(`${out}/desktop-preferences-tests.json`,JSON.stringify({results,errors,scope:'Native settings API mocked; actual registry/tray behavior requires Windows runtime'},null,2));
  console.log(JSON.stringify({passed:results.length,errors}));
} finally {await browser.close();}
