const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const net = require('node:net');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const serverDir = path.resolve(process.argv[2]);
const node = process.argv[3] || process.execPath;
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'seqra-lifecycle-'));
const children = [];
const listeners = [];
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
async function bind(port = 0, host = '127.0.0.1') {
  const server = net.createServer();
  await new Promise((resolve, reject) => { server.once('error', reject); server.listen(port, host, resolve); });
  listeners.push(server); return server;
}
async function close(server) { if (server.listening) await new Promise(resolve => server.close(resolve)); }
async function freePort() { const s = await bind(); const port = s.address().port; await close(s); return port; }
function launch(data, port, lan) {
  const child = spawn(node, [path.join(serverDir, 'src/index.js')], { cwd: serverDir,
    env: { ...process.env, SEQRA_DATA_DIR: data, PORT: String(port), LAN_PORT: String(lan) }, stdio: ['ignore', 'pipe', 'pipe'] });
  child.output = ''; child.stdout.on('data', b => child.output += b); child.stderr.on('data', b => child.output += b);
  child.done = new Promise((resolve, reject) => { child.once('error', reject); child.once('close', resolve); });
  children.push(child); return child;
}
async function waitExit(child) {
  const timer = setTimeout(() => child.kill('SIGKILL'), 8000);
  try { return await child.done; } finally { clearTimeout(timer); }
}
async function ready(child, data, port) {
  for (let i = 0; i < 80; i++) {
    assert.equal(child.exitCode, null, child.output);
    try {
      const r = await fetch(`http://127.0.0.1:${port}/health`, { signal: AbortSignal.timeout(300) });
      const pid = fs.readFileSync(path.join(data, 'security/server.pid'), 'utf8');
      if (r.ok && Number(pid) === child.pid) return;
    } catch {}
    await delay(100);
  }
  throw new Error('Server did not become ready: ' + child.output);
}
(async () => {
  const data = path.join(root, 'normal');
  const port = await freePort(); let lan = await freePort();
  while (lan === port) lan = await freePort();
  const first = launch(data, port, lan); await ready(first, data, port);
  const pidPath = path.join(data, 'security/server.pid');
  const duplicate = launch(data, port, lan);
  assert.equal(await waitExit(duplicate), 1);
  assert.match(duplicate.output, /EADDRINUSE/);
  assert.equal(Number(fs.readFileSync(pidPath, 'utf8')), first.pid);
  assert.equal((await fetch(`http://127.0.0.1:${port}/health`)).status, 200);
  console.log('PASS duplicate start fails clearly and preserves live server PID and health');
  first.kill('SIGTERM'); assert.equal(await waitExit(first), 0);
  assert.equal(fs.existsSync(pidPath), false);
  for (let i = 0; i < 2; i++) {
    const restarted = launch(data, port, lan); await ready(restarted, data, port);
    restarted.kill('SIGTERM'); assert.equal(await waitExit(restarted), 0);
    assert.equal(fs.existsSync(pidPath), false);
  }
  console.log('PASS stop and restart twice release both endpoints and clean PID');
  const blocker = await bind(lan, '0.0.0.0');
  const partialData = path.join(root, 'partial'); fs.mkdirSync(path.join(partialData, 'security'), { recursive: true });
  const oldPID = path.join(partialData, 'security/server.pid'); fs.writeFileSync(oldPID, '12345');
  const partial = launch(partialData, port, lan);
  assert.equal(await waitExit(partial), 1, partial.output);
  assert.match(partial.output, new RegExp(`EADDRINUSE port=${lan}`));
  assert.equal(fs.readFileSync(oldPID, 'utf8'), '12345');
  const released = await bind(port); await close(released);
  assert.ok(blocker.listening);
  console.log('PASS LAN port conflict releases desktop port, preserves prior PID, and leaves unrelated listener intact');
  await close(blocker);
  const recovered = launch(partialData, port, lan); await ready(recovered, partialData, port);
  recovered.kill('SIGTERM'); assert.equal(await waitExit(recovered), 0);
  console.log('PASS server starts after conflicting port is released');
})().catch(error => { console.error(error); process.exitCode = 1; }).finally(async () => {
  for (const child of children) { if (child.exitCode === null) { child.kill('SIGTERM'); await waitExit(child); } }
  for (const server of listeners) await close(server);
  fs.rmSync(root, { recursive: true, force: true });
});
