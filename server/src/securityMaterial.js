const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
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

// Minimal DER writer for a self-signed TLS leaf. Signing and key generation use
// Node's audited crypto implementation; no external openssl executable is needed
// on a fresh Windows installation. This encodes a fixed certificate structure,
// never parses or verifies untrusted ASN.1.
function der(tag, ...values) {
  const body = Buffer.concat(values.map(value => Buffer.isBuffer(value) ? value : Buffer.from(value)));
  let length = Buffer.from([body.length]);
  if (body.length >= 128) {
    const octets = []; let size = body.length;
    while (size > 0) { octets.unshift(size & 255); size = Math.floor(size / 256); }
    length = Buffer.from([0x80 | octets.length, ...octets]);
  }
  return Buffer.concat([Buffer.from([tag]), length, body]);
}
const sequence = (...values) => der(0x30, ...values);
const oid = hex => der(0x06, Buffer.from(hex, "hex"));
const integer = bytes => der(0x02, bytes[0] & 0x80 ? Buffer.concat([Buffer.from([0]), bytes]) : bytes);
const pem = (label, value) => `-----BEGIN ${label}-----\n${value.toString("base64").match(/.{1,64}/g).join("\n")}\n-----END ${label}-----\n`;

function generateCertificate() {
  ensureDirectory();
  const { publicKey, privateKey } = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });
  const sha256RSA = sequence(oid("2a864886f70d01010b"), der(0x05));
  const name = sequence(der(0x31, sequence(oid("550403"), der(0x0c, "Seqra Local Sync"))));
  const notBefore = new Date(Date.now() - 24 * 60 * 60 * 1000);
  const notAfter = new Date(Date.now() + 825 * 24 * 60 * 60 * 1000);
  const time = date => der(0x18, date.toISOString().replace(/[-:T]/g, "").replace(/\.\d{3}Z$/, "Z"));
  const extension = (id, value, critical = false) => sequence(oid(id), ...(critical ? [der(0x01, [0xff])] : []), der(0x04, value));
  const extensions = der(0xa3, sequence(
    extension("551d13", sequence(), true),
    extension("551d0f", der(0x03, [5, 0xa0]), true),
    extension("551d25", sequence(oid("2b06010505070301"))),
    extension("551d11", sequence(der(0x82, "seqra.local"), der(0x87, [127, 0, 0, 1]))),
  ));
  const tbs = sequence(der(0xa0, integer(Buffer.from([2]))), integer(crypto.randomBytes(16)), sha256RSA,
    name, sequence(time(notBefore), time(notAfter)), name, publicKey.export({ type: "spki", format: "der" }), extensions);
  const signature = crypto.sign("RSA-SHA256", tbs, privateKey);
  const certificate = sequence(tbs, sha256RSA, der(0x03, Buffer.from([0]), signature));
  const x509 = new crypto.X509Certificate(certificate);
  if (!x509.checkPrivateKey(privateKey) || !x509.verify(publicKey)) throw new Error("生成的局域网证书校验失败");
  fs.writeFileSync(TLS_KEY_PATH, privateKey.export({ type: "pkcs8", format: "pem" }), { mode: 0o600 });
  fs.writeFileSync(TLS_CERT_PATH, pem("CERTIFICATE", certificate), { mode: 0o644 });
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
