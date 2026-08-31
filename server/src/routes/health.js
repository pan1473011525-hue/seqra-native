const { Router } = require("express");
const { getDatabase } = require("../db");
const {
  SERVICE_NAME,
  VERSION,
  SYNC_GUARD_VERSION,
  MIN_SYNC_PROTOCOL_VERSION,
  MAX_SYNC_PROTOCOL_VERSION,
  SYNC_CAPABILITIES,
} = require("../config");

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
    protocol: {
      minimum: MIN_SYNC_PROTOCOL_VERSION,
      maximum: MAX_SYNC_PROTOCOL_VERSION,
      capabilities: SYNC_CAPABILITIES,
    },
    time: new Date().toISOString(),
    serverId: meta.server_id || null,
    schemaVersion: meta.schema_version || null,
    security: {
      lanTLSRequired: true,
      certificatePinning: true,
      lanRequestsRequireDeviceSignature: true,
      replayProtection: true,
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
    minimumSyncProtocolVersion: MIN_SYNC_PROTOCOL_VERSION,
    maximumSyncProtocolVersion: MAX_SYNC_PROTOCOL_VERSION,
    capabilities: SYNC_CAPABILITIES,
  });
});

module.exports = router;
