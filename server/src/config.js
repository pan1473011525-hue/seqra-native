const path = require("node:path");
const os = require("node:os");

const PORT = parseInt(process.env.PORT || "3100", 10);
const HOST = "127.0.0.1";
const LAN_PORT = parseInt(process.env.LAN_PORT || String(PORT + 1), 10);
const LAN_HOST = "0.0.0.0";

const DATA_DIR = (() => {
  if (process.env.SEQRA_DATA_DIR) {
    return path.resolve(process.env.SEQRA_DATA_DIR);
  }
  if (process.platform === "win32") {
    return path.resolve(process.env.APPDATA || path.join(os.homedir(), "AppData", "Roaming"), "Seqra");
  }
  return path.resolve(process.env.HOME || os.homedir(), "Library", "Application Support", "Seqra");
})();
const DB_PATH = path.join(DATA_DIR, "seqra.sqlite");

const SERVICE_NAME = "seqra-lan-server";
const VERSION = require("../package.json").version;
const API_VERSION = "v1";
const SYNC_GUARD_VERSION = "seqra-2.4-secure-sync-2026-08-31";
const MIN_SYNC_PROTOCOL_VERSION = 5;
const MAX_SYNC_PROTOCOL_VERSION = 5;
const SYNC_CAPABILITIES = [
  "preserve-local-pull",
  "p256-request-signing",
  "nonce-replay-protection",
  "tls-certificate-pinning",
  "workspace-optimistic-locking",
  "daily-placement-sync",
];

module.exports = {
  PORT,
  HOST,
  LAN_PORT,
  LAN_HOST,
  DATA_DIR,
  DB_PATH,
  SERVICE_NAME,
  VERSION,
  API_VERSION,
  SYNC_GUARD_VERSION,
  MIN_SYNC_PROTOCOL_VERSION,
  MAX_SYNC_PROTOCOL_VERSION,
  SYNC_CAPABILITIES,
};
