const express = require("express");
const { PORT, HOST, SERVICE_NAME, VERSION } = require("./config");
const { openDatabase } = require("./db");
const healthRoutes = require("./routes/health");
const apiRoutes = require("./routes/api");
const pairingRoutes = require("./routes/pairing");
const syncRoutes = require("./routes/sync");
const errorHandler = require("./middleware/errorHandler");
const securityGuard = require("./middleware/securityGuard");

console.log(`[${SERVICE_NAME}] v${VERSION} starting...`);

const db = openDatabase();
console.log(`[db] opened ${db.name}`);

const serverId = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("server_id");
console.log(`[server] id: ${serverId.value}`);

const app = express();
app.use(express.json({
  verify: (req, _res, buf) => {
    req.rawBody = Buffer.from(buf);
  },
}));

// CORS — allow Tauri webview cross-origin requests (127.0.0.1:1420 → 127.0.0.1:3100)
app.use((_req, res, next) => {
  res.header("Access-Control-Allow-Origin", "*");
  res.header("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS");
  res.header("Access-Control-Allow-Headers", "Content-Type, X-Seqra-Device-Id, X-Seqra-Timestamp, X-Seqra-Nonce, X-Seqra-Signature");
  if (_req.method === "OPTIONS") return res.sendStatus(200);
  next();
});

app.use(securityGuard);

app.use("/", healthRoutes);
app.use("/", apiRoutes);
app.use("/", pairingRoutes);
app.use("/", syncRoutes);

app.use(errorHandler);

app.listen(PORT, HOST, () => {
  console.log(`[server] listening on http://${HOST}:${PORT}`);
  console.log(`[server] health: http://127.0.0.1:${PORT}/health`);
});
