const { Router } = require("express");
const { getDatabase } = require("../db");
const { SERVICE_NAME, VERSION } = require("../config");

const router = Router();

router.get("/health", (_req, res) => {
  const db = getDatabase();
  const meta = db
    .prepare("SELECT key, value FROM server_meta")
    .all()
    .reduce((acc, row) => {
      acc[row.key] = row.value;
      return acc;
    }, {});

  res.json({
    ok: true,
    service: SERVICE_NAME,
    version: VERSION,
    time: new Date().toISOString(),
    serverId: meta.server_id || null,
    schemaVersion: meta.schema_version || null,
  });
});

router.get("/version", (_req, res) => {
  res.json({
    service: SERVICE_NAME,
    version: VERSION,
    apiVersion: "v1",
  });
});

module.exports = router;
