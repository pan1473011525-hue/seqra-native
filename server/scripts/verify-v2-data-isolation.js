const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const net = require('node:net');
const { spawn, execFileSync } = require('node:child_process');
const root = path.resolve(process.argv[2]);
assert.ok(root.startsWith('/tmp/seqra-data-isolation.') || root.startsWith('/private/tmp/seqra-data-isolation.'));
const debug = JSON.parse(fs.readFileSync(path.join(root, 'debug.json')));
const release = JSON.parse(fs.readFileSync(path.join(root, 'release.json')));
const realRelease = JSON.parse(fs.readFileSync(path.join(root, 'release-default.json')));
assert.equal(realRelease.data, path.join(os.homedir(), 'Library/Application Support/Seqra'));
// Read-only before/after evidence for the real Release location. All server
// processes below still run exclusively under the disposable HOME.
const releasePaths = [realRelease.data, ...['seqra.sqlite', 'security/desktop-token', 'security/lan-server-cert.pem', 'logs/sync-server.log']
  .map(item => path.join(realRelease.data, item))];
function releaseListing() {
  return releasePaths.map(file => fs.existsSync(file)
    ? execFileSync('/bin/ls', ['-ld', file], { encoding: 'utf8' }).trimEnd()
    : `${file}: absent`).join('\n') + '\n';
}
const releaseBefore = releaseListing();
fs.writeFileSync(path.join(root, 'release-before-ls.txt'), releaseBefore);
assert.notEqual(debug.data, release.data);
assert.notEqual(debug.environment.PORT, release.environment.PORT);
assert.notEqual(debug.environment.LAN_PORT, release.environment.LAN_PORT);
const children = [];
async function freePort() {
  const server = net.createServer();
  await new Promise((resolve, reject) => { server.once('error', reject); server.listen(0, '127.0.0.1', resolve); });
  const port = server.address().port;
  await new Promise(resolve => server.close(resolve));
  return port;
}
async function start(config) {
  assert.ok(config.data.startsWith(root));
  assert.equal(config.logs, path.join(config.data, 'logs'));
  assert.equal(config.environment.SEQRA_DATA_DIR, config.data);
  fs.mkdirSync(config.logs, { recursive: true });
  const log = fs.openSync(path.join(config.logs, 'sync-server.log'), 'w', 0o600);
  const port = await freePort();
  let lan = await freePort();
  while (lan === port) lan = await freePort();
  const child = spawn(process.execPath, [path.resolve(__dirname, '../src/index.js')], {
    env: { ...process.env, ...config.environment, PORT: String(port), LAN_PORT: String(lan) },
    stdio: ['ignore', log, log],
  });
  fs.closeSync(log);
  child.done = new Promise(resolve => child.once('exit', resolve)); children.push(child);
  for (let i = 0; i < 80; i++) {
    assert.equal(child.exitCode, null);
    try { if ((await fetch(`http://127.0.0.1:${port}/health`)).ok) break; } catch {}
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert.equal((await fetch(`http://127.0.0.1:${port}/health`)).status, 200);
  const command = execFileSync('/bin/ps', ['eww', '-p', String(child.pid), '-o', 'command='], { encoding: 'utf8' });
  assert.ok(command.includes(`SEQRA_DATA_DIR=${config.data}`));
  for (const item of ['seqra.sqlite', 'security/desktop-token', 'security/lan-server-cert.pem', 'logs/sync-server.log']) {
    assert.ok(fs.statSync(path.join(config.data, item)).size > 0, item);
  }
  console.log(`PASS pid=${child.pid} SEQRA_DATA_DIR=${config.data}: database/token/certificate/logs isolated`);
}
(async () => {
  console.log(`PASS Release default path unchanged: ${realRelease.data}`);
  await start(debug); await start(release);
  assert.notEqual(fs.readFileSync(path.join(debug.data, 'security/desktop-token'), 'utf8'),
    fs.readFileSync(path.join(release.data, 'security/desktop-token'), 'utf8'));
  const timeout = execFileSync(process.execPath, ['-e', 'const db = require(process.argv[1]).openDatabase(); console.log(db.pragma("busy_timeout", {simple:true})); db.close();', path.resolve(__dirname, '../src/db.js')],
    { env: { ...process.env, SEQRA_DATA_DIR: path.join(root, 'timeout') }, encoding: 'utf8' });
  assert.match(timeout, /5000/);
  console.log('PASS concurrent Debug/Release configuration processes; busy_timeout=5000 ms');
  const releaseAfter = releaseListing();
  fs.writeFileSync(path.join(root, 'release-after-ls.txt'), releaseAfter);
  assert.equal(releaseAfter, releaseBefore, 'Real Release file listings changed during isolated verification');
  console.log('PASS real Release ls -ld before/after byte-identical (read-only observation)');
})().catch(error => { console.error(error); process.exitCode = 1; }).finally(async () => {
  for (const child of children) {
    if (child.exitCode === null) { child.kill('SIGTERM'); await child.done; }
  }
});
