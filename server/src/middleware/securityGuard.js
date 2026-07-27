const { getDatabase } = require("../db");
const { isLocalRequest, isPublicNetworkRequest, verifyDeviceSignature } = require("../security");

const PUBLIC_PATHS = [
  { method: "GET", prefix: "/health" },
  { method: "GET", prefix: "/api/v1/bootstrap" },
  { method: "POST", prefix: "/api/v1/pairing/generate" },
  { method: "POST", prefix: "/api/v1/pairing/verify" },
];

function isPublicPath(req) {
  const path = req.path || req.url || "/";
  return PUBLIC_PATHS.some((entry) => req.method === entry.method && path.startsWith(entry.prefix));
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

    if (isPublicPath(req) || isLocalRequest(req)) {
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

    verifyDeviceSignature({ req, bodyBuffer: req.rawBody || Buffer.alloc(0), device });
    db.prepare("UPDATE devices SET last_seen_at = ? WHERE id = ?").run(new Date().toISOString(), deviceId);
    next();
  } catch (err) {
    next(err);
  }
}

module.exports = securityGuard;
