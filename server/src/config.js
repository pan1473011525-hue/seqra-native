const path = require("node:path");
const os = require("node:os");

const PORT = parseInt(process.env.PORT || "3100", 10);
const HOST = "0.0.0.0";

const DATA_DIR = (() => {
  if (process.platform === "win32") {
    return path.resolve(process.env.APPDATA || path.join(os.homedir(), "AppData", "Roaming"), "Seqra");
  }
  return path.resolve(process.env.HOME || os.homedir(), "Library", "Application Support", "Seqra");
})();
const DB_PATH = path.join(DATA_DIR, "seqra.sqlite");

const SERVICE_NAME = "seqra-lan-server";
const VERSION = "0.1.0";
const API_VERSION = "v1";
const SYNC_GUARD_VERSION = "ios-desktop-field-guard-2026-06-30b";

module.exports = { PORT, HOST, DATA_DIR, DB_PATH, SERVICE_NAME, VERSION, API_VERSION, SYNC_GUARD_VERSION };
