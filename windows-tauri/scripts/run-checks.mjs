import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const app = fileURLToPath(new URL('../',import.meta.url));
const suites = {
  unit: ['progress-parity','cycle-boundaries','summary-parity','network-sync','branch-color-preferences'],
  browser: ['interaction-refinements','desktop-parity','desktop-preferences','task-progress-browser','cycle-today-browser','summary-browser','network-ui','sync-store-browser','space-parity-browser','fields-keyboard','data-metrics-browser','trash-parity-browser','branch-color-browser','task-page-browser','model-backup-settings-browser','space-design-browser'],
};
const kind=process.argv[2]||'unit';
if(!suites[kind]) throw new Error('Choose unit or browser');
// Browser suites use an isolated invoke mock, never the native app or user DB.
// Start `npm run dev -- --host 127.0.0.1` first and install Chrome on this machine.
for(const name of suites[kind]) {
  await new Promise((resolve,reject)=>{
    const child=spawn(process.execPath,[`tests/${name}.mjs`],{cwd:app,stdio:'inherit',env:process.env});
    child.on('error',reject);child.on('exit',code=>code===0?resolve():reject(new Error(`${name} failed (${code})`)));
  });
}
