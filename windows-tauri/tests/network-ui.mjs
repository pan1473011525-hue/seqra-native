import {createRequire} from 'node:module';
import {mkdir,writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url);
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const out=process.env.SEQRA_TEST_OUTPUT||fileURLToPath(new URL('../../docs/verification/Seqra-Windows-2.8.0/',import.meta.url));
await mkdir(out,{recursive:true});
const browser=await chromium.launch({channel:'chrome',headless:true});
const page=await browser.newPage({viewport:{width:1040,height:900}});
const errors=[],results=[];
page.on('pageerror',e=>errors.push(e.message));
await page.addInitScript(()=>{
  const data={tasks:[],spaces:[],spaceModules:[],cycles:[]};
  window.__requests=[];window.__serverRunning=false;window.__devices=[{id:'phone',device_name:'测试 iPhone',platform:'ios',last_seen_at:null,created_at:'2026-10-12'}];
  window.__TAURI_INTERNALS__={invoke:async(cmd,args={})=>{
    if(cmd==='load_planner_v2_data')return data;
    if(cmd==='load_daily_focus_v2'||cmd==='load_daily_focus_all_v2'||cmd==='load_daily_focus_outbox_v2'||cmd==='load_work_activities_v2')return [];
    if(cmd==='load_desktop_preferences')return {launchAtLogin:false,closeAction:'hide',restoreWindowState:true};
    if(cmd==='get_or_create_device_identity')return {deviceId:'windows',publicKeyRawBase64:'mock-public-key'};
    if(cmd==='lan_server_status')return {running:window.__serverRunning,port:3101};
    if(cmd==='start_lan_server'){window.__serverRunning=true;return {running:true,port:3101};}
    if(cmd==='stop_lan_server'){window.__serverRunning=false;return {running:false,port:3101};}
    if(cmd==='discover_local_network')return {resolvedServerUrl:'https://192.168.1.20:3101'};
    if(cmd==='seqra_http_request'){
      const r=args.request;window.__requests.push(r);const u=new URL(r.url);let value;
      if(u.pathname==='/health')return {status:200,body:JSON.stringify({ok:true,service:'seqra-lan-server',protocol:{minimum:5,maximum:5},serverId:u.hostname==='127.0.0.1'?'local-server':'mac-server'})};
      if(u.pathname.endsWith('/sync/push'))value={accepted:[],rejected:[],spaceAccepted:[],spaceRejected:[],moduleAccepted:[],moduleRejected:[]};
      else if(u.pathname.endsWith('/pairing/generate')){
        const expiresAt=new Date(Date.now()+120000).toISOString();
        const qr={app:'Seqra',type:'seqra-pairing',version:3,server:'https://192.168.1.20:3101',pairingCode:'123456',expiresAt,security:{transport:'tls-certificate-pinning',certificateSHA256:'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='}};
        value={pairingCode:'123456',serverURL:qr.server,qrPayload:JSON.stringify(qr),expiresAt};
      } else if(u.pathname.endsWith('/pairing/verify'))value={deviceId:'paired-windows'};
      else if(u.pathname.endsWith('/devices')&&r.method==='GET')value=window.__devices;
      else if(u.pathname.endsWith('/devices/phone')&&r.method==='DELETE'){window.__devices=[];value={removed:'phone'};}
      else value=[];
      return {status:200,body:JSON.stringify({ok:true,data:value})};
    }
    return null;
  }};
});
const check=(name,value)=>{assert.ok(value,name);results.push({name,pass:true});};
try{
  await page.goto('http://127.0.0.1:1420');
  await page.getByRole('button',{name:'设置',exact:true}).click();
  await page.getByRole('tab',{name:'手机同步',exact:true}).click();
  await page.getByRole('button',{name:'启动服务',exact:true}).click();
  await page.getByText('运行中 · HTTPS 3101',{exact:true}).waitFor();
  await page.getByRole('button',{name:'复制配对信息',exact:true}).waitFor();
  check('start waits for workspace bridge then generates TLS QR',await page.evaluate(()=>window.__requests.some(r=>r.url.includes('/sync/push'))&&window.__requests.some(r=>r.url.includes('/pairing/generate'))));
  await page.screenshot({path:`${out}/15-secure-pairing.png`,animations:'disabled'});
  await page.getByRole('dialog',{name:'连接手机',exact:true}).getByRole('button',{name:'完成',exact:true}).click();
  await page.screenshot({path:`${out}/10-secure-sync.png`,animations:'disabled'});
  const beforeSync=await page.evaluate(()=>window.__requests.filter(r=>r.url.includes('/sync/push')).length);
  await page.getByRole('button',{name:'立即同步',exact:true}).click();
  await page.waitForFunction(before=>window.__requests.filter(r=>r.url.includes('/sync/push')).length>before,beforeSync);
  check('local immediate sync uses workspace bridge',true);
  check('1040px sync form fits viewport',await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  await page.getByRole('button',{name:'移除',exact:true}).click();
  await page.getByRole('dialog').getByRole('button',{name:'移除设备',exact:true}).click();
  await page.getByText('暂无已配对设备',{exact:true}).waitFor();
  check('device revocation confirmed and refreshed',await page.evaluate(()=>window.__devices.length===0));
  await page.getByRole('button',{name:'停止服务',exact:true}).click();
  await page.getByRole('button',{name:'启动服务',exact:true}).waitFor();
  await page.getByText('连接其他电脑',{exact:true}).click();
  await page.getByLabel('完整配对信息',{exact:true}).fill(JSON.stringify({app:'Seqra',type:'seqra-pairing',version:3,server:'https://192.168.1.30:3101',pairingCode:'654321',expiresAt:new Date(Date.now()+60000).toISOString(),security:{transport:'tls-certificate-pinning',certificateSHA256:'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='}}));
  await page.getByRole('button',{name:'安全配对',exact:true}).click();
  await page.getByText('已配对 · 请求签名与服务器证书校验已启用',{exact:true}).waitFor();
  check('complete pairing payload stores bound cert and assigned identity',await page.evaluate(()=>{const c=JSON.parse(localStorage.getItem('seqra.lanSync.config'));return c.deviceId==='paired-windows'&&c.host==='https://192.168.1.30'&&c.port==='3101'&&c.certificateSHA256.length===44;}));
  await page.getByRole('button',{name:'测试连接',exact:true}).click();
  await page.getByText('连接成功，同步协议兼容',{exact:true}).waitFor();
  check('health request uses pinned native transport',await page.evaluate(()=>window.__requests.some(r=>r.url==='https://192.168.1.30:3101/health'&&r.certificateSHA256?.length===44)));
  check('no uncaught errors',errors.length===0);
  await writeFile(`${out}/network-ui-tests.json`,JSON.stringify({results,errors,scope:'Isolated Chromium/Tauri mock; production Rust TLS verified by network-harness'},null,2));
  console.log(JSON.stringify({passed:results.length,errors}));
}finally{await browser.close();}
