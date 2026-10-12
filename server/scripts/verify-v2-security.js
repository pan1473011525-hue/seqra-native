#!/usr/bin/env node

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const express = require("express");

const tempHome = fs.mkdtempSync(path.join(os.tmpdir(), "seqra-v2-security-"));
process.env.HOME = tempHome;
process.env.SEQRA_DATA_DIR = path.join(tempHome, "data");

const { openDatabase } = require("../src/db");
const securityGuard = require("../src/middleware/securityGuard");
const requireJSONBody = require("../src/middleware/requireJSONBody");
const pairingRoutes = require("../src/routes/pairing");
const errorHandler = require("../src/middleware/errorHandler");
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
  let server;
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

    const localRequest = request({
      url: "/api/v1/tasks",
      remoteAddress: "127.0.0.1",
      headers: { "X-Seqra-Desktop-Token": readOrCreateDesktopToken() },
    });
    assert.equal(await runGuard(localRequest), null);
    assert.deepEqual(localRequest.seqraIdentity, { kind: "desktop" });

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

    const invalidKey = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" }).privateKey;
    const invalidSignature = crypto.sign("sha256", Buffer.from(canonicalRequest(signedRequest, Buffer.alloc(0))), invalidKey).toString("base64");
    const invalidRequest = { ...signedRequest, get(name) {
      return name.toLowerCase() === "x-seqra-signature" ? invalidSignature : signedRequest.get(name);
    } };
    assert.equal((await runGuard(invalidRequest))?.code, "SEQRA_SIGNATURE_INVALID");
    assert.equal(invalidRequest.seqraIdentity, undefined);
    assert.equal(db.prepare("SELECT COUNT(*) AS count FROM request_nonces WHERE device_id = ? AND nonce = ?").get(deviceId, nonce).count, 0);
    assert.equal(await runGuard(signedRequest), null);
    assert.deepEqual(signedRequest.seqraIdentity, { kind: "device", deviceId });
    const replay = await runGuard(signedRequest);
    assert.equal(replay?.code, "SEQRA_REQUEST_REPLAYED");
    assert.equal(replay?.status, 409);

    // Real router requests use the production guard with a simulated socket
    // address, so LAN identity/ownership is exercised on a loopback test server.
    const app = express();
    app.use(express.json({ verify(req, _res, buffer) { req.rawBody = Buffer.from(buffer); } }));
    app.use((req, res, next) => {
      const guarded = request({ method: req.method, url: req.originalUrl, headers: req.headers,
        body: req.rawBody || Buffer.alloc(0), secure: true,
        remoteAddress: req.get("x-test-loopback") === "1" ? "127.0.0.1" : "192.168.1.25" });
      securityGuard(guarded, res, (error) => {
        req.seqraIdentity = guarded.seqraIdentity;
        next(error);
      });
    });
    app.use(requireJSONBody);
    app.use(pairingRoutes);
    app.use(errorHandler);
    server = app.listen(0, "127.0.0.1");
    await new Promise(resolve => server.once("listening", resolve));
    const baseURL = `http://127.0.0.1:${server.address().port}`;
    function signedOptions(method, url) {
      const headers = { "X-Seqra-Device-Id": deviceId,
        "X-Seqra-Timestamp": String(Date.now()), "X-Seqra-Nonce": crypto.randomUUID() };
      const req = request({ method, url, headers, secure: true, remoteAddress: "192.168.1.25" });
      headers["X-Seqra-Signature"] = crypto.sign("sha256", Buffer.from(canonicalRequest(req, Buffer.alloc(0))), privateKey).toString("base64");
      return { method, headers };
    }
    const emptyPairing = await fetch(`${baseURL}/api/v1/pairing/verify`, { method: "POST" });
    assert.equal(emptyPairing.status, 400);
    assert.equal((await emptyPairing.json()).error.code, "INVALID_JSON_BODY");
    const otherDeviceID = crypto.randomUUID();
    db.prepare(`INSERT INTO devices (id, user_id, device_name, platform, public_key, public_key_format, created_at)
      VALUES (?, 'local_user', 'Other device', 'ios', ?, 'spki-der', ?)`)
      .run(otherDeviceID, publicKey.export({ format: "der", type: "spki" }).toString("base64"), now);
    const ownList = await fetch(`${baseURL}/api/v1/devices`, signedOptions("GET", "/api/v1/devices"));
    assert.equal(ownList.status, 200);
    assert.deepEqual((await ownList.json()).data.map(device => device.id), [deviceId]);
    const otherPath = `/api/v1/devices/${otherDeviceID}`;
    const blockedDelete = await fetch(baseURL + otherPath, signedOptions("DELETE", otherPath));
    assert.equal(blockedDelete.status, 403);
    assert.equal((await blockedDelete.json()).error.code, "SEQRA_DEVICE_FORBIDDEN");
    assert.ok(db.prepare("SELECT id FROM devices WHERE id = ?").get(otherDeviceID));
    const desktopHeaders = { "X-Test-Loopback": "1", "X-Seqra-Desktop-Token": readOrCreateDesktopToken() };
    const desktopList = await fetch(`${baseURL}/api/v1/devices`, { headers: desktopHeaders });
    assert.equal((await desktopList.json()).data.length, 2);
    assert.equal((await fetch(baseURL + otherPath, { method: "DELETE", headers: desktopHeaders })).status, 200);
    const ownPath = `/api/v1/devices/${deviceId}`;
    assert.equal((await fetch(baseURL + ownPath, signedOptions("DELETE", ownPath))).status, 200);
    assert.equal((await fetch(`${baseURL}/api/v1/devices`, signedOptions("GET", "/api/v1/devices"))).status, 401);
    console.log("PASS unauthenticated empty pairing body=400; LAN lists/deletes self only; desktop manages all devices");
    console.log("PASS signature verification precedes nonce consumption and authenticated identity assignment");
    console.log("Seqra v2 security verification passed.");
  } finally {
    if (server) await new Promise(resolve => server.close(resolve));
    db.close();
    fs.rmSync(tempHome, { recursive: true, force: true });
  }
}

run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
