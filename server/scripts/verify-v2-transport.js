#!/usr/bin/env node

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const https = require("node:https");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { spawn } = require("node:child_process");

function reservePort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const port = server.address().port;
      server.close(() => resolve(port));
    });
  });
}

function httpsJSON({ port, path: requestPath, method = "GET", body, headers = {} }) {
  return new Promise((resolve, reject) => {
    const payload = body === undefined ? null : Buffer.from(JSON.stringify(body));
    let peerFingerprint;
    const req = https.request({
      hostname: "127.0.0.1",
      port,
      path: requestPath,
      method,
      rejectUnauthorized: false,
      headers: payload
        ? { ...headers, "Content-Type": "application/json", "Content-Length": payload.length }
        : headers,
    }, (res) => {
      const peer = res.socket.getPeerCertificate();
      if (peer?.raw) {
        peerFingerprint = crypto.createHash("sha256").update(peer.raw).digest("base64");
      }
      const chunks = [];
      res.on("data", (chunk) => chunks.push(chunk));
      res.on("end", () => {
        const raw = Buffer.concat(chunks).toString("utf8");
        resolve({ status: res.statusCode, body: raw ? JSON.parse(raw) : null, peerFingerprint });
      });
    });
    req.on("socket", (socket) => {
      socket.once("secureConnect", () => {
        const raw = socket.getPeerCertificate().raw;
        peerFingerprint = crypto.createHash("sha256").update(raw).digest("base64");
      });
    });
    req.on("error", reject);
    if (payload) req.write(payload);
    req.end();
  });
}

async function run() {
  const dataDirectory = fs.mkdtempSync(path.join(os.tmpdir(), "seqra-v2-transport-"));
  const desktopPort = await reservePort();
  const lanPort = await reservePort();
  const child = spawn(process.execPath, [path.join(__dirname, "../src/index.js")], {
    env: { ...process.env, PATH: "", SEQRA_DATA_DIR: dataDirectory, PORT: String(desktopPort), LAN_PORT: String(lanPort) },
    stdio: ["ignore", "pipe", "pipe"],
  });

  let output = "";
  const ready = new Promise((resolve, reject) => {
    const append = (chunk) => {
      output += chunk.toString();
      if (output.includes("secure LAN endpoint")) resolve();
    };
    child.stdout.on("data", append);
    child.stderr.on("data", append);
    child.once("exit", (code) => reject(new Error(`server exited before ready (${code}): ${output}`)));
  });

  try {
    await Promise.race([
      ready,
      new Promise((_, reject) => setTimeout(() => reject(new Error(`server start timeout: ${output}`)), 10000)),
    ]);
    const token = fs.readFileSync(path.join(dataDirectory, "security/desktop-token"), "utf8").trim();
    const health = await fetch(`http://127.0.0.1:${desktopPort}/health`);
    assert.equal(health.status, 200);
    const healthMetadata = await health.json();
    assert.equal(healthMetadata.version, require("../package.json").version);
    assert.equal(healthMetadata.protocol.minimum, 5);
    assert.equal(healthMetadata.protocol.maximum, 5);
    const versionResponse = await fetch(`http://127.0.0.1:${desktopPort}/version`, { headers: { "X-Seqra-Desktop-Token": token } });
    assert.equal(versionResponse.status, 200);
    const versionMetadata = await versionResponse.json();
    assert.equal(versionMetadata.version, healthMetadata.version);
    assert.equal(versionMetadata.apiVersion, "v1");
    assert.equal(versionMetadata.minimumSyncProtocolVersion, 5);
    assert.equal(versionMetadata.maximumSyncProtocolVersion, 5);
    console.log(`PASS health/version display ${healthMetadata.version}; API v1 and sync protocol v5 unchanged`);

    // Exercise the actual production parser, above the former 100 KiB limit.
    const bulkTasks = Array.from({ length: 351 }, (_, index) => ({
      id: crypto.randomUUID(), title: `Bulk ${index}`, description: "备注".repeat(500),
      start_date: "2026-10-12", due_date: "2026-10-12", version: 1,
    }));
    let acceptedCount = 0;
    for (let offset = 0; offset < bulkTasks.length; offset += 150) {
      const payload = JSON.stringify({ syncProtocolVersion: 5, platform: "macos", deviceId: "desktop",
        tasks: bulkTasks.slice(offset, offset + 150) });
      assert.ok(Buffer.byteLength(payload) > 100 * 1024);
      assert.ok(Buffer.byteLength(payload) <= 512 * 1024);
      const pushed = await fetch(`http://127.0.0.1:${desktopPort}/api/v1/sync/push`, {
        method: "POST", headers: { "Content-Type": "application/json", "X-Seqra-Desktop-Token": token }, body: payload,
      });
      assert.equal(pushed.status, 200);
      const receipt = await pushed.json();
      assert.equal(receipt.data.rejected.length, 0);
      acceptedCount += receipt.data.accepted.length;
    }
    assert.equal(acceptedCount, 351);
    const oversized = await fetch(`http://127.0.0.1:${desktopPort}/api/v1/sync/push`, {
      method: "POST", headers: { "Content-Type": "application/json", "X-Seqra-Desktop-Token": token },
      body: JSON.stringify({ padding: "x".repeat(1024 * 1024) }),
    });
    assert.equal(oversized.status, 413);
    assert.equal((await oversized.json()).error.code, "PAYLOAD_TOO_LARGE");
    const emptyBody = await fetch(`http://127.0.0.1:${desktopPort}/api/v1/pairing/generate`, {
      method: "POST", headers: { "X-Seqra-Desktop-Token": token },
    });
    assert.equal(emptyBody.status, 400);
    assert.equal((await emptyBody.json()).error.code, "INVALID_JSON_BODY");
    console.log("PASS production parser returns safe 400/413 responses");
    console.log("PASS production body limit: 351 tasks accepted in 3 batches above 100 KiB; over 1 MiB rejected with 413");

    const generated = await fetch(`http://127.0.0.1:${desktopPort}/api/v1/pairing/generate`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Seqra-Desktop-Token": token },
      body: JSON.stringify({ serverURL: `https://127.0.0.1:${lanPort}` }),
    });
    assert.equal(generated.status, 200);
    const generatedBody = await generated.json();
    const qr = JSON.parse(generatedBody.data.qrPayload);
    assert.equal(qr.security.transport, "tls-certificate-pinning");

    const remoteGenerate = await httpsJSON({
      port: lanPort,
      path: "/api/v1/pairing/generate",
      method: "POST",
      body: { serverURL: `https://127.0.0.1:${lanPort}` },
    });
    assert.equal(remoteGenerate.status, 401);
    assert.equal(remoteGenerate.peerFingerprint, qr.security.certificateSHA256);

    const { publicKey } = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" });
    const paired = await httpsJSON({
      port: lanPort,
      path: "/api/v1/pairing/verify",
      method: "POST",
      body: {
        pairingCode: qr.pairingCode,
        deviceName: "Transport Test",
        platform: "ios",
        publicKey: publicKey.export({ format: "der", type: "spki" }).toString("base64"),
        publicKeyFormat: "spki-der",
      },
      headers: { "X-Seqra-Desktop-Token": token },
    });
    assert.equal(paired.status, 200);
    assert.match(paired.body.data.deviceId, /^[0-9a-f-]{36}$/i);
    assert.equal(paired.peerFingerprint, qr.security.certificateSHA256);
    console.log("Seqra v2 secure transport verification passed.");
  } finally {
    child.kill("SIGTERM");
    await new Promise((resolve) => child.once("exit", resolve));
    fs.rmSync(dataDirectory, { recursive: true, force: true });
  }
}

run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
