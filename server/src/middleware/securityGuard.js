const { getDatabase } = require("../db");
const {
  consumeDeviceNonce,
  isLocalRequest,
  isPublicNetworkRequest,
  verifyDeviceSignature,
} = require("../security");
const { desktopTokenMatches } = require("../securityMaterial");

const PUBLIC_LAN_PATHS = [
  { method: "GET", prefix: "/health" },
  { method: "POST", prefix: "/api/v1/pairing/verify" },
];

function isPublicLANPath(req) {
  const path = req.path || req.url || "/";
  return PUBLIC_LAN_PATHS.some((entry) => req.method === entry.method && path.startsWith(entry.prefix));
}

function fail(code, message, status = 401) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  throw err;
}

function securityGuard(req, _res, next) {
  try {
    if (isPublicNetworkRequest(req)) {
      fail("SEQRA_PUBLIC_HTTP_BLOCKED", "Seqra LAN server 不接受公网明文 HTTP 请求", 403);
    }

    const local = isLocalRequest(req);
    if (local && req.method === "GET" && req.path === "/health") {
      next();
      return;
    }

    if (local) {
      if (!desktopTokenMatches(req.get("x-seqra-desktop-token"))) {
        fail("SEQRA_DESKTOP_TOKEN_REQUIRED", "本机请求缺少 Seqra 桌面实例授权", 401);
      }
      req.seqraIdentity = { kind: "desktop" };
      next();
      return;
    }

    if (isPublicLANPath(req)) {
      if (req.method === "POST" && req.path.startsWith("/api/v1/pairing/verify") && !req.secure) {
        fail("SEQRA_TLS_REQUIRED", "设备配对必须使用 HTTPS", 426);
      }
      next();
      return;
    }

    const deviceId = (req.get("x-seqra-device-id") || "").trim();
    if (!deviceId) {
      fail("SEQRA_DEVICE_REQUIRED", "请求缺少 Seqra 设备身份", 401);
    }

    const db = getDatabase();
    const device = db.prepare(`
      SELECT id, public_key, public_key_format, revoked_at
      FROM devices
      WHERE id = ?
    `).get(deviceId);
    if (!device || device.revoked_at) {
      fail("SEQRA_DEVICE_UNAUTHORIZED", "设备未配对或已被移除", 401);
    }

    const verified = verifyDeviceSignature({ req, bodyBuffer: req.rawBody || Buffer.alloc(0), device });
    consumeDeviceNonce(db, deviceId, verified.nonce, verified.timestamp);
    db.prepare("UPDATE devices SET last_seen_at = ? WHERE id = ?").run(new Date().toISOString(), deviceId);
    req.seqraIdentity = { kind: "device", deviceId };
    next();
  } catch (err) {
    next(err);
  }
}

module.exports = securityGuard;
