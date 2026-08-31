const crypto = require("node:crypto");
const net = require("node:net");

const SIGNATURE_HEADERS = {
  deviceId: "x-seqra-device-id",
  timestamp: "x-seqra-timestamp",
  nonce: "x-seqra-nonce",
  signature: "x-seqra-signature",
};

function sha256Base64(data) {
  return crypto.createHash("sha256").update(data || Buffer.alloc(0)).digest("base64");
}

function normalizeRemoteAddress(value) {
  if (!value) return "";
  if (value.startsWith("::ffff:")) return value.slice("::ffff:".length);
  return value;
}

function isLoopbackAddress(value) {
  const address = normalizeRemoteAddress(value);
  return address === "127.0.0.1" || address === "::1" || address === "localhost";
}

function isPrivateAddress(value) {
  const address = normalizeRemoteAddress(value);
  if (isLoopbackAddress(address)) return true;
  if (net.isIP(address) === 4) {
    const parts = address.split(".").map(Number);
    return parts[0] === 10
      || (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31)
      || (parts[0] === 192 && parts[1] === 168)
      || (parts[0] === 169 && parts[1] === 254);
  }
  if (net.isIP(address) === 6) {
    const lower = address.toLowerCase();
    return lower === "::1" || lower.startsWith("fc") || lower.startsWith("fd") || lower.startsWith("fe80");
  }
  return false;
}

function fail(code, message, status = 401) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  throw err;
}

function requestPath(req) {
  return req.originalUrl || req.url || "/";
}

function canonicalRequest(req, bodyBuffer) {
  const timestamp = req.get(SIGNATURE_HEADERS.timestamp) || "";
  const nonce = req.get(SIGNATURE_HEADERS.nonce) || "";
  return [
    req.method.toUpperCase(),
    requestPath(req),
    timestamp,
    nonce,
    sha256Base64(bodyBuffer),
  ].join("\n");
}

function publicKeyFromStoredDevice(row) {
  const value = row?.public_key;
  const format = row?.public_key_format || "p256-raw";
  if (!value) return null;

  if (format === "spki-der") {
    return crypto.createPublicKey({
      key: Buffer.from(value, "base64"),
      format: "der",
      type: "spki",
    });
  }

  const raw = Buffer.from(value, "base64");
  if (raw.length !== 65 || raw[0] !== 0x04) {
    throw new Error("Invalid P-256 raw public key");
  }
  const x = raw.subarray(1, 33).toString("base64url");
  const y = raw.subarray(33, 65).toString("base64url");
  return crypto.createPublicKey({
    key: { kty: "EC", crv: "P-256", x, y },
    format: "jwk",
  });
}

function verifyDeviceSignature({ req, bodyBuffer, device }) {
  const timestamp = Number(req.get(SIGNATURE_HEADERS.timestamp) || 0);
  const nonce = req.get(SIGNATURE_HEADERS.nonce) || "";
  const signature = req.get(SIGNATURE_HEADERS.signature) || "";
  if (!timestamp || !nonce || !signature) {
    fail("SEQRA_SIGNATURE_REQUIRED", "请求缺少 Seqra 设备签名", 401);
  }

  const skew = Math.abs(Date.now() - timestamp);
  if (skew > 5 * 60 * 1000) {
    fail("SEQRA_SIGNATURE_EXPIRED", "Seqra 设备签名已过期", 401);
  }

  const publicKey = publicKeyFromStoredDevice(device);
  if (!publicKey) {
    fail("SEQRA_DEVICE_KEY_MISSING", "设备缺少公钥，请重新配对", 401);
  }

  const verifier = crypto.createVerify("sha256");
  verifier.update(canonicalRequest(req, bodyBuffer));
  verifier.end();
  const ok = verifier.verify(publicKey, Buffer.from(signature, "base64"));
  if (!ok) {
    fail("SEQRA_SIGNATURE_INVALID", "Seqra 设备签名无效", 401);
  }
  return { nonce, timestamp };
}

function consumeDeviceNonce(db, deviceId, nonce, timestamp) {
  const now = Date.now();
  db.prepare("DELETE FROM request_nonces WHERE expires_at < ?").run(now);
  try {
    db.prepare(`
      INSERT INTO request_nonces (device_id, nonce, request_timestamp, expires_at)
      VALUES (?, ?, ?, ?)
    `).run(deviceId, nonce, timestamp, now + 5 * 60 * 1000);
  } catch (error) {
    if (String(error.code || "").includes("SQLITE_CONSTRAINT")) {
      fail("SEQRA_REQUEST_REPLAYED", "该同步请求已处理，已拒绝重复执行", 409);
    }
    throw error;
  }
}

function isPublicNetworkRequest(req) {
  const remote = req.socket?.remoteAddress || req.ip || "";
  return !isPrivateAddress(remote);
}

function isLocalRequest(req) {
  const remote = req.socket?.remoteAddress || req.ip || "";
  return isLoopbackAddress(remote);
}

module.exports = {
  SIGNATURE_HEADERS,
  canonicalRequest,
  consumeDeviceNonce,
  isLocalRequest,
  isPrivateAddress,
  isPublicNetworkRequest,
  normalizeRemoteAddress,
  verifyDeviceSignature,
};
