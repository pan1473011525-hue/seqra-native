const { Router } = require("express");
const crypto = require("node:crypto");
const { getDatabase } = require("../db");
const { ensureTLSMaterial } = require("../securityMaterial");

const router = Router();

// ── helpers ──────────────────────────────────────────────

function ok(data) {
  return { ok: true, data };
}

function fail(code, message, status = 500) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  throw err;
}

// ── In-memory pairing code store ─────────────────────────

const pairingStore = new Map(); // code -> { serverURL, expiresAt, attempts }
const verifyAttemptsByAddress = new Map();
const MAX_CODE_ATTEMPTS = 5;
const MAX_ADDRESS_ATTEMPTS = 12;
const ADDRESS_WINDOW_MS = 5 * 60 * 1000;

function cleanExpiredCodes() {
  const now = Date.now();
  for (const [code, entry] of pairingStore) {
    if (entry.expiresAt < now) {
      pairingStore.delete(code);
    }
  }
}

function generatePairingCode() {
  return String(crypto.randomInt(100000, 1000000));
}

function assertVerifyRateLimit(req) {
  const address = req.socket?.remoteAddress || req.ip || "unknown";
  const now = Date.now();
  const entry = verifyAttemptsByAddress.get(address);
  if (!entry || entry.resetAt <= now) {
    verifyAttemptsByAddress.set(address, { count: 1, resetAt: now + ADDRESS_WINDOW_MS });
    return;
  }
  entry.count += 1;
  if (entry.count > MAX_ADDRESS_ATTEMPTS) {
    fail("PAIRING_RATE_LIMITED", "配对尝试过多，请稍后重新生成配对码", 429);
  }
}

// ── POST /api/v1/pairing/generate ────────────────────────
// Called by the desktop to create a pairing code + QR payload.

router.post("/api/v1/pairing/generate", (req, res) => {
  cleanExpiredCodes();

  const code = generatePairingCode();
  const expiresAt = Date.now() + 120_000; // 2 minutes
  const serverURL = req.body.serverURL || `https://127.0.0.1:3101`;
  if (!String(serverURL).startsWith("https://")) {
    fail("PAIRING_TLS_REQUIRED", "配对地址必须使用 HTTPS", 400);
  }
  const { certificateSHA256 } = ensureTLSMaterial();

  pairingStore.set(code, { serverURL, expiresAt, attempts: 0 });

  const payload = JSON.stringify({
    app: "Seqra",
    type: "seqra-pairing",
    version: 3,
    server: serverURL,
    pairingCode: code,
    security: {
      requestSigning: "p256-ecdsa-sha256",
      transport: "tls-certificate-pinning",
      certificateSHA256,
      publicKeyFormats: ["p256-raw", "spki-der"],
    },
    expiresAt: new Date(expiresAt).toISOString(),
  });

  res.json(ok({
    pairingCode: code,
    serverURL,
    qrPayload: payload,
    expiresAt: new Date(expiresAt).toISOString(),
  }));
});

// ── POST /api/v1/pairing/verify ──────────────────────────
// Called by iOS to verify a scanned pairing code and register the device.

router.post("/api/v1/pairing/verify", (req, res) => {
  assertVerifyRateLimit(req);
  const db = getDatabase();
  const code = (req.body.pairingCode || "").trim();
  const deviceName = (req.body.deviceName || "iPhone").trim();
  const platform = (req.body.platform || "ios").trim();
  const publicKey = (req.body.publicKey || "").trim();
  const publicKeyFormat = (req.body.publicKeyFormat || "p256-raw").trim();

  if (!code) {
    fail("MISSING_CODE", "pairingCode 不能为空", 400);
  }
  if (!publicKey) {
    fail("DEVICE_KEY_REQUIRED", "当前 Seqra 同步要求设备公钥，请升级手机端后重新配对", 426);
  }
  if (!["p256-raw", "spki-der"].includes(publicKeyFormat)) {
    fail("DEVICE_KEY_FORMAT_UNSUPPORTED", "设备公钥格式不支持", 400);
  }

  cleanExpiredCodes();
  const entry = pairingStore.get(code);

  if (!entry) {
    fail("INVALID_CODE", "配对码无效或已过期", 401);
  }
  entry.attempts += 1;
  if (entry.attempts > MAX_CODE_ATTEMPTS) {
    pairingStore.delete(code);
    fail("PAIRING_CODE_LOCKED", "配对码尝试次数过多，请在电脑端重新生成", 429);
  }

  // Register the device
  const deviceId = crypto.randomUUID();
  const now = new Date().toISOString();

  db.prepare(`
    INSERT INTO devices (id, user_id, device_name, platform, public_key, public_key_format, last_seen_at, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).run(deviceId, "local_user", deviceName, platform, publicKey, publicKeyFormat, now, now);

  // Remove used code
  pairingStore.delete(code);

  res.json(ok({
    deviceId,
    deviceName,
    platform,
    serverURL: entry.serverURL,
    pairedAt: now,
  }));
});

// ── GET /api/v1/devices ──────────────────────────────────

router.get("/api/v1/devices", (req, res) => {
  const db = getDatabase();
  const identity = req.seqraIdentity;
  if (!identity) fail("SEQRA_DEVICE_UNAUTHORIZED", "设备未获授权", 401);
  const rows = db.prepare(`
    SELECT id, user_id, device_name, platform, last_seen_at, created_at
    FROM devices
    ${identity.kind === "desktop" ? "" : "WHERE id = ?"}
    ORDER BY created_at DESC
  `).all(...(identity.kind === "desktop" ? [] : [identity.deviceId]));
  res.json({ ok: true, data: rows, count: rows.length });
});

// ── DELETE /api/v1/devices/:id ───────────────────────────

router.delete("/api/v1/devices/:id", (req, res) => {
  const db = getDatabase();
  const id = req.params.id;
  const identity = req.seqraIdentity;
  if (!identity) fail("SEQRA_DEVICE_UNAUTHORIZED", "设备未获授权", 401);
  if (identity.kind !== "desktop" && identity.deviceId !== id) {
    fail("SEQRA_DEVICE_FORBIDDEN", "设备只能移除自己的配对", 403);
  }

  const existing = db.prepare("SELECT id FROM devices WHERE id = ?").get(id);
  if (!existing) {
    fail("NOT_FOUND", `设备不存在: ${id}`, 404);
  }

  db.prepare("DELETE FROM devices WHERE id = ?").run(id);
  res.json(ok({ removed: id }));
});

module.exports = router;
