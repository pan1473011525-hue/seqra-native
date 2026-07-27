const { Router } = require("express");
const { getDatabase } = require("../db");
const { SERVICE_NAME, VERSION, SYNC_GUARD_VERSION } = require("../config");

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
    syncGuardVersion: SYNC_GUARD_VERSION,
    time: new Date().toISOString(),
    serverId: meta.server_id || null,
    schemaVersion: meta.schema_version || null,
    security: {
      publicHttpBlocked: true,
      lanRequestsRequireDeviceSignature: true,
      requestSignature: "p256-ecdsa-sha256",
      databaseEncryption: "pending-sqlcipher",
    },
  });
});

router.get("/version", (_req, res) => {
  res.json({
    service: SERVICE_NAME,
    version: VERSION,
    apiVersion: "v1",
    syncGuardVersion: SYNC_GUARD_VERSION,
  });
});

module.exports = router;
