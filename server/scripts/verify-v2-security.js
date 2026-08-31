#!/usr/bin/env node

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const tempHome = fs.mkdtempSync(path.join(os.tmpdir(), "seqra-v2-security-"));
process.env.HOME = tempHome;

const { openDatabase } = require("../src/db");
const securityGuard = require("../src/middleware/securityGuard");
const { canonicalRequest } = require("../src/security");
const { readOrCreateDesktopToken } = require("../src/securityMaterial");

function runGuard(req) {
  return new Promise((resolve) => {
    securityGuard(req, {}, (error) => resolve(error || null));
  });
}

function request({ method = "GET", url = "/api/v1/tasks", remoteAddress, headers = {}, body = Buffer.alloc(0), secure = false }) {
  const normalized = Object.fromEntries(Object.entries(headers).map(([key, value]) => [key.toLowerCase(), value]));
  return {
    method,
    path: url.split("?")[0],
    url,
    originalUrl: url,
    socket: { remoteAddress },
    rawBody: body,
    secure,
    get(name) { return normalized[name.toLowerCase()]; },
  };
}

async function run() {
  const db = openDatabase();
  try {
    const blockedPairingGenerate = await runGuard(request({
      method: "POST",
      url: "/api/v1/pairing/generate",
      remoteAddress: "192.168.1.25",
      secure: true,
    }));
    assert.equal(blockedPairingGenerate?.code, "SEQRA_DEVICE_REQUIRED");

    const blockedLocal = await runGuard(request({
      url: "/api/v1/tasks",
      remoteAddress: "127.0.0.1",
    }));
    assert.equal(blockedLocal?.code, "SEQRA_DESKTOP_TOKEN_REQUIRED");

    const allowedLocal = await runGuard(request({
      url: "/api/v1/tasks",
      remoteAddress: "127.0.0.1",
      headers: { "X-Seqra-Desktop-Token": readOrCreateDesktopToken() },
    }));
    assert.equal(allowedLocal, null);

    const { privateKey, publicKey } = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" });
    const deviceId = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO devices (id, user_id, device_name, platform, public_key, public_key_format, created_at)
      VALUES (?, 'local_user', 'Security Test', 'ios', ?, 'spki-der', ?)
    `).run(deviceId, publicKey.export({ format: "der", type: "spki" }).toString("base64"), now);

    const timestamp = String(Date.now());
    const nonce = crypto.randomUUID();
    const unsignedRequest = request({
      url: "/api/v1/tasks?includeDeleted=1",
      remoteAddress: "192.168.1.25",
      secure: true,
      headers: {
        "X-Seqra-Device-Id": deviceId,
        "X-Seqra-Timestamp": timestamp,
        "X-Seqra-Nonce": nonce,
      },
    });
    const signer = crypto.createSign("sha256");
    signer.update(canonicalRequest(unsignedRequest, Buffer.alloc(0)));
    signer.end();
    const signature = signer.sign(privateKey).toString("base64");
    const signedRequest = request({
      url: "/api/v1/tasks?includeDeleted=1",
      remoteAddress: "192.168.1.25",
      secure: true,
      headers: {
        "X-Seqra-Device-Id": deviceId,
        "X-Seqra-Timestamp": timestamp,
        "X-Seqra-Nonce": nonce,
        "X-Seqra-Signature": signature,
      },
    });

    assert.equal(await runGuard(signedRequest), null);
    const replay = await runGuard(signedRequest);
    assert.equal(replay?.code, "SEQRA_REQUEST_REPLAYED");
    assert.equal(replay?.status, 409);

    console.log("Seqra v2 security verification passed.");
  } finally {
    db.close();
    fs.rmSync(tempHome, { recursive: true, force: true });
  }
}

run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
