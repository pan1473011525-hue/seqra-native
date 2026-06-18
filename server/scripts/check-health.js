#!/usr/bin/env node

// Health check helper for xiaoma-planner-lan-server.
// Usage:
//   node scripts/check-health.js
//   SERVER_URL=http://10.100.11.86:3100 node scripts/check-health.js

const serverURL = process.env.SERVER_URL || "http://127.0.0.1:3100";
const healthURL = serverURL.replace(/\/+$/, "") + "/health";

fetch(healthURL)
  .then((res) => {
    if (!res.ok) {
      throw new Error(`HTTP ${res.status}`);
    }
    return res.json();
  })
  .then((body) => {
    if (!body.ok) {
      throw new Error("server returned ok=false");
    }

    console.log("ok:             true");
    console.log("service:        " + body.service);
    console.log("version:        " + body.version);
    console.log("serverId:       " + (body.serverId || "N/A"));
    console.log("schemaVersion:  " + (body.schemaVersion || "N/A"));
    console.log("time:           " + body.time);
  })
  .catch((err) => {
    console.error("health check failed: " + err.message);
    process.exit(1);
  });
