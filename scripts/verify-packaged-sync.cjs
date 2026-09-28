// Verify the actual bundle, using an isolated database and ephemeral ports.
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const net = require('node:net');
const https = require('node:https');
const { spawn } = require('node:child_process');
const { createRequire } = require('node:module');
const assert = require('node:assert/strict');

async function port() {
  const server = net.createServer();
  await new Promise((resolve, reject) => { server.once('error', reject); server.listen(0, '127.0.0.1', resolve); });
  const value = server.address().port;
  await new Promise(resolve => server.close(resolve));
  return value;
}
(async () => {
  const resources = path.resolve(process.argv[2]);
  const serverDir = path.join(resources, 'sync-server');
  const requireServer = createRequire(path.join(serverDir, 'package.json'));
  requireServer('express');
  const Database = requireServer('better-sqlite3');
  const db = new Database(':memory:');
  assert.equal(db.prepare('SELECT 1 AS ok').get().ok, 1); db.close();
  const data = fs.mkdtempSync(path.join(os.tmpdir(), 'seqra-packaged-sync-'));
  const desktopPort = await port();
  let lanPort = await port();
  while (lanPort === desktopPort) lanPort = await port();
  const child = spawn(path.join(resources, 'node/bin/node'), [path.join(serverDir, 'src/index.js')], {
    cwd: serverDir, env: { ...process.env, SEQRA_DATA_DIR: data, PORT: String(desktopPort), LAN_PORT: String(lanPort) },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let output = '';
  child.stdout.on('data', chunk => { output += chunk; });
  child.stderr.on('data', chunk => { output += chunk; });
  let spawnError;
  child.on('error', error => { spawnError = error; });
  try {
    const base = `http://127.0.0.1:${desktopPort}`;
    let healthy = false;
    for (let i = 0; i < 80; i++) {
      if (spawnError) throw spawnError;
      if (child.exitCode !== null) throw new Error('Bundled sync server exited: ' + output);
      try { healthy = (await fetch(base + '/health', { signal: AbortSignal.timeout(500) })).ok; } catch {}
      if (healthy) break;
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    assert.ok(healthy, 'Bundled sync server must become healthy');
    const token = fs.readFileSync(path.join(data, 'security/desktop-token'), 'utf8').trim();
    const url = base + '/api/v1/pairing/generate';
    const denied = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    assert.equal(denied.status, 401, 'Pairing still requires desktop authorization');
    const response = await fetch(url, { method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Seqra-Desktop-Token': token },
      body: JSON.stringify({ serverURL: `https://127.0.0.1:${lanPort}` }) });
    const result = await response.json();
    assert.equal(response.status, 200, JSON.stringify(result));
    assert.match(result.data.pairingCode, /^\d{6}$/);
    const qr = JSON.parse(result.data.qrPayload);
    assert.equal(qr.security.transport, 'tls-certificate-pinning');
    assert.ok(qr.security.certificateSHA256);
    const ca = fs.readFileSync(path.join(data, 'security/lan-server-cert.pem'));
    await new Promise((resolve, reject) => {
      https.get(`https://127.0.0.1:${lanPort}/health`, { ca, timeout: 2000 }, res => {
        res.resume(); res.on('end', () => res.statusCode === 200 ? resolve() : reject(new Error('TLS health failed')));
      }).on('error', reject).on('timeout', function() { this.destroy(new Error('TLS health timed out')); });
    });
    console.log('PASS packaged Node + Express + SQLite + HTTP health + authorized pairing QR + verified TLS health; unauthorized pairing rejected');
  } finally {
    if (child.exitCode === null) {
      const closed = new Promise(resolve => child.once('close', resolve));
      child.kill('SIGTERM');
      const timer = setTimeout(() => child.kill('SIGKILL'), 2000);
      await closed; clearTimeout(timer);
    }
    fs.rmSync(data, { recursive: true, force: true });
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
