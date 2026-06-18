const Database = require("better-sqlite3");
const path = require("node:path");
const fs = require("node:fs");
const crypto = require("node:crypto");
const { DB_PATH } = require("./config");

let db;

function openDatabase() {
  const dir = path.dirname(DB_PATH);
  fs.mkdirSync(dir, { recursive: true });

  db = new Database(DB_PATH);
  db.pragma("journal_mode = WAL");
  db.pragma("foreign_keys = ON");

  db.exec(`
    CREATE TABLE IF NOT EXISTS server_meta (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
  `);

  const now = new Date().toISOString();

  const upsert = db.prepare(`
    INSERT INTO server_meta (key, value, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(key) DO UPDATE SET
      value = excluded.value,
      updated_at = excluded.updated_at;
  `);

  upsert.run("schema_version", "1", now);

  const existingId = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("server_id");
  if (!existingId) {
    upsert.run("server_id", crypto.randomUUID(), now);
  }

  const existingCreatedAt = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("created_at");
  if (!existingCreatedAt) {
    upsert.run("created_at", now, now);
  }

  return db;
}

function getDatabase() {
  if (!db) {
    throw new Error("Database not initialized. Call openDatabase() first.");
  }
  return db;
}

module.exports = { openDatabase, getDatabase };
