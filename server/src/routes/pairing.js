const { Router } = require("express");
const crypto = require("node:crypto");
const { getDatabase } = require("../db");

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

const pairingStore = new Map(); // code -> { serverURL, expiresAt, deviceId }

function cleanExpiredCodes() {
  const now = Date.now();
  for (const [code, entry] of pairingStore) {
    if (entry.expiresAt < now) {
      pairingStore.delete(code);
    }
  }
}

function generatePairingCode() {
  return String(Math.floor(100000 + Math.random() * 900000)); // 6-digit
}

// ── POST /api/v1/pairing/generate ────────────────────────
// Called by the desktop to create a pairing code + QR payload.

router.post("/api/v1/pairing/generate", (req, res) => {
  cleanExpiredCodes();

  const code = generatePairingCode();
  const expiresAt = Date.now() + 120_000; // 2 minutes
  const serverURL = req.body.serverURL || `http://127.0.0.1:3100`;

  pairingStore.set(code, { serverURL, expiresAt, deviceId: null });

  const payload = JSON.stringify({
    app: "Seqra",
    server: serverURL,
    pairingCode: code,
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
  const db = getDatabase();
  const code = (req.body.pairingCode || "").trim();
  const deviceName = (req.body.deviceName || "iPhone").trim();
  const platform = (req.body.platform || "ios").trim();

  if (!code) {
    fail("MISSING_CODE", "pairingCode 不能为空", 400);
  }

  cleanExpiredCodes();
  const entry = pairingStore.get(code);

  if (!entry) {
    fail("INVALID_CODE", "配对码无效或已过期", 401);
  }

  // Register the device
  const deviceId = crypto.randomUUID();
  const now = new Date().toISOString();

  db.prepare(`
    INSERT INTO devices (id, user_id, device_name, platform, last_seen_at, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
  `).run(deviceId, "local_user", deviceName, platform, now, now);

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

router.get("/api/v1/devices", (_req, res) => {
  const db = getDatabase();
  const rows = db.prepare(`
    SELECT id, user_id, device_name, platform, last_seen_at, created_at
    FROM devices
    ORDER BY created_at DESC
  `).all();
  res.json({ ok: true, data: rows, count: rows.length });
});

// ── DELETE /api/v1/devices/:id ───────────────────────────

router.delete("/api/v1/devices/:id", (req, res) => {
  const db = getDatabase();
  const id = req.params.id;

  const existing = db.prepare("SELECT id FROM devices WHERE id = ?").get(id);
  if (!existing) {
    fail("NOT_FOUND", `设备不存在: ${id}`, 404);
  }

  db.prepare("DELETE FROM devices WHERE id = ?").run(id);
  res.json(ok({ removed: id }));
});

module.exports = router;
