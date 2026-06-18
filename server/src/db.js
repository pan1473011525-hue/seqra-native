const Database = require("better-sqlite3");
const path = require("node:path");
const fs = require("node:fs");
const { DB_PATH } = require("./config");
const { initializeSchema } = require("./schema");

let db;

function openDatabase() {
  const dir = path.dirname(DB_PATH);
  fs.mkdirSync(dir, { recursive: true });

  db = new Database(DB_PATH);
  db.pragma("journal_mode = WAL");
  db.pragma("foreign_keys = ON");

  initializeSchema(db);

  return db;
}

function getDatabase() {
  if (!db) {
    throw new Error("Database not initialized. Call openDatabase() first.");
  }
  return db;
}

module.exports = { openDatabase, getDatabase };
