const express = require("express");
const { PORT, HOST, SERVICE_NAME, VERSION } = require("./config");
const { openDatabase } = require("./db");
const healthRoutes = require("./routes/health");
const apiRoutes = require("./routes/api");
const pairingRoutes = require("./routes/pairing");
const syncRoutes = require("./routes/sync");
const errorHandler = require("./middleware/errorHandler");

console.log(`[${SERVICE_NAME}] v${VERSION} starting...`);

const db = openDatabase();
console.log(`[db] opened ${db.name}`);

const serverId = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("server_id");
console.log(`[server] id: ${serverId.value}`);

const app = express();
app.use(express.json());

app.use("/", healthRoutes);
app.use("/", apiRoutes);
app.use("/", pairingRoutes);
app.use("/", syncRoutes);

app.use(errorHandler);

app.listen(PORT, HOST, () => {
  console.log(`[server] listening on http://${HOST}:${PORT}`);
  console.log(`[server] health: http://127.0.0.1:${PORT}/health`);
});
