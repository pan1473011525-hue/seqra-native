const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const { DATA_DIR } = require("./config");

const SECURITY_DIR = path.join(DATA_DIR, "security");
const DESKTOP_TOKEN_PATH = path.join(SECURITY_DIR, "desktop-token");
const TLS_KEY_PATH = path.join(SECURITY_DIR, "lan-server-key.pem");
const TLS_CERT_PATH = path.join(SECURITY_DIR, "lan-server-cert.pem");
const SERVER_PID_PATH = path.join(SECURITY_DIR, "server.pid");

function ensureDirectory() {
  fs.mkdirSync(SECURITY_DIR, { recursive: true, mode: 0o700 });
  try { fs.chmodSync(SECURITY_DIR, 0o700); } catch {}
}

function readOrCreateDesktopToken() {
  ensureDirectory();
  if (!fs.existsSync(DESKTOP_TOKEN_PATH)) {
    fs.writeFileSync(DESKTOP_TOKEN_PATH, crypto.randomBytes(32).toString("base64url"), {
      encoding: "utf8",
      mode: 0o600,
      flag: "wx",
    });
  }
  try { fs.chmodSync(DESKTOP_TOKEN_PATH, 0o600); } catch {}
  return fs.readFileSync(DESKTOP_TOKEN_PATH, "utf8").trim();
}

function generateCertificate() {
  ensureDirectory();
  const openssl = fs.existsSync("/usr/bin/openssl") ? "/usr/bin/openssl" : "openssl";
  const result = spawnSync(openssl, [
    "req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes",
    "-days", "825", "-subj", "/CN=Seqra Local Sync",
    "-addext", "subjectAltName=DNS:seqra.local,IP:127.0.0.1",
    "-keyout", TLS_KEY_PATH, "-out", TLS_CERT_PATH,
  ], { encoding: "utf8" });
  if (result.status !== 0) {
    throw new Error(`无法生成 Seqra 局域网 TLS 证书: ${result.stderr || result.stdout}`);
  }
  try { fs.chmodSync(TLS_KEY_PATH, 0o600); } catch {}
  try { fs.chmodSync(TLS_CERT_PATH, 0o644); } catch {}
}

function ensureTLSMaterial() {
  if (!fs.existsSync(TLS_KEY_PATH) || !fs.existsSync(TLS_CERT_PATH)) {
    generateCertificate();
  }
  const key = fs.readFileSync(TLS_KEY_PATH);
  const cert = fs.readFileSync(TLS_CERT_PATH);
  const x509 = new crypto.X509Certificate(cert);
  const certificateSHA256 = crypto.createHash("sha256").update(x509.raw).digest("base64");
  return { key, cert, certificateSHA256 };
}

function desktopTokenMatches(value) {
  const expected = Buffer.from(readOrCreateDesktopToken());
  const actual = Buffer.from(String(value || ""));
  return actual.length === expected.length && crypto.timingSafeEqual(actual, expected);
}

function writeServerPID() {
  ensureDirectory();
  fs.writeFileSync(SERVER_PID_PATH, String(process.pid), { encoding: "utf8", mode: 0o600 });
  const cleanup = () => {
    try {
      if (fs.readFileSync(SERVER_PID_PATH, "utf8").trim() === String(process.pid)) {
        fs.unlinkSync(SERVER_PID_PATH);
      }
    } catch {}
  };
  process.once("exit", cleanup);
}

module.exports = {
  DESKTOP_TOKEN_PATH,
  desktopTokenMatches,
  ensureTLSMaterial,
  readOrCreateDesktopToken,
  writeServerPID,
};
