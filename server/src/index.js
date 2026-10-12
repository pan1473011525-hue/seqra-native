const express = require("express");
const https = require("node:https");
const {
  PORT, HOST, LAN_PORT, LAN_HOST, SERVICE_NAME, VERSION,
} = require("./config");
const { openDatabase } = require("./db");
const healthRoutes = require("./routes/health");
const apiRoutes = require("./routes/api");
const pairingRoutes = require("./routes/pairing");
const syncRoutes = require("./routes/sync");
const errorHandler = require("./middleware/errorHandler");
const securityGuard = require("./middleware/securityGuard");
const requireJSONBody = require("./middleware/requireJSONBody");
const { ensureTLSMaterial, readOrCreateDesktopToken, writeServerPID } = require("./securityMaterial");

console.log(`[${SERVICE_NAME}] v${VERSION} starting...`);

const db = openDatabase();
console.log(`[db] opened ${db.name}`);

const serverId = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("server_id");
console.log(`[server] id: ${serverId.value}`);

const app = express();
app.disable("x-powered-by");
// Mac sends <= 512 KiB batches; 1 MiB leaves headroom for other v5 clients
// while retaining a bounded parser allocation.
app.use(express.json({
  limit: "1mb",
  verify: (req, _res, buf) => {
    req.rawBody = Buffer.from(buf);
  },
}));

// Native clients send no Origin. Browser/webview callers are restricted to
// explicitly trusted local origins and still need the desktop instance token.
const allowedOrigins = new Set([
  "http://127.0.0.1:1420",
  "http://localhost:1420",
  "tauri://localhost",
]);
app.use((req, res, next) => {
  const origin = req.get("origin");
  if (origin && !allowedOrigins.has(origin)) {
    return res.status(403).json({ ok: false, error: { code: "SEQRA_ORIGIN_BLOCKED", message: "来源未获 Seqra 桌面端授权" } });
  }
  if (origin) res.header("Access-Control-Allow-Origin", origin);
  res.header("Vary", "Origin");
  res.header("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS");
  res.header("Access-Control-Allow-Headers", "Content-Type, X-Seqra-Desktop-Token, X-Seqra-Device-Id, X-Seqra-Timestamp, X-Seqra-Nonce, X-Seqra-Signature");
  if (req.method === "OPTIONS") return res.sendStatus(204);
  next();
});

app.use(securityGuard);
app.use(requireJSONBody);

app.use("/", healthRoutes);
app.use("/", apiRoutes);
app.use("/", pairingRoutes);
app.use("/", syncRoutes);

app.use(errorHandler);

readOrCreateDesktopToken();
const tls = ensureTLSMaterial();
// Publish ownership only after BOTH endpoints are listening. A failed duplicate
// must not overwrite or remove the PID of the healthy service.
const desktopServer = require("node:http").createServer(app);
const lanServer = https.createServer({ key: tls.key, cert: tls.cert }, app);
let stopping = false;
function shutdown(code) {
  if (stopping) return;
  stopping = true;
  let pending = 2;
  const closed = () => { if (--pending === 0) process.exit(code); };
  desktopServer.close(closed);
  lanServer.close(closed);
  setTimeout(() => process.exit(code), 2000).unref();
}
for (const server of [desktopServer, lanServer]) {
  server.on("error", error => {
    console.error(`[SEQRA_START_FAILED] ${error.code || "ERROR"} port=${error.port || "unknown"}: ${error.message}`);
    shutdown(1);
  });
}
process.once("SIGTERM", () => shutdown(0));
process.once("SIGINT", () => shutdown(0));
desktopServer.listen(PORT, HOST, () => {
  lanServer.listen(LAN_PORT, LAN_HOST, () => {
    writeServerPID();
    console.log(`[server] desktop endpoint: http://${HOST}:${PORT}`);
    console.log(`[server] secure LAN endpoint: https://${LAN_HOST}:${LAN_PORT}`);
    console.log(`[server] certificate sha256: ${tls.certificateSHA256}`);
  });
});
