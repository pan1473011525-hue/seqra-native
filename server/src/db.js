const Database = require("better-sqlite3");
const path = require("node:path");
const fs = require("node:fs");
const { DB_PATH } = require("./config");
const { initializeSchema, SCHEMA_VERSION } = require("./schema");

let db;

function openDatabase() {
  const dir = path.dirname(DB_PATH);
  fs.mkdirSync(dir, { recursive: true });
  const wasPresentAtOpen = fs.existsSync(DB_PATH);

  db = new Database(DB_PATH);
  db.pragma("busy_timeout = 5000");
  db.pragma("journal_mode = WAL");
  db.pragma("foreign_keys = ON");

  // Schema v2/v3 changes Task semantics and adds Space/Task Step integrity. Take a
  // SQLite-consistent snapshot before touching an existing application database,
  // then run all DDL and metadata updates as one transaction. A failed migration
  // leaves the live database unchanged and the backup available for recovery.
  if (wasPresentAtOpen && requiresSchemaMigration(db)) {
    createSchemaMigrationBackup(db, dir);
  }

  db.transaction(() => initializeSchema(db))();

  return db;
}

function requiresSchemaMigration(database) {
  if (!tableExists(database, "tasks")) return false;

  const version = tableExists(database, "server_meta")
    ? Number(database.prepare("SELECT value FROM server_meta WHERE key = 'schema_version'").pluck().get() || 1)
    : 1;
  const taskColumns = tableColumns(database, "tasks");
  const hasSpaceModules = tableExists(database, "space_modules");
  const hasIntegrityTriggers = ["seqra_tasks_validate_insert", "seqra_tasks_validate_update"].every((name) =>
    Boolean(database.prepare("SELECT 1 FROM sqlite_master WHERE type = 'trigger' AND name = ? LIMIT 1").get(name))
  );

  return version < SCHEMA_VERSION
    || !taskColumns.has("parent_task_id")
    || !taskColumns.has("step_order")
    || !taskColumns.has("space_module_id")
    || !taskColumns.has("cycle_id")
    || !taskColumns.has("started_at")
    || !taskColumns.has("completed_at")
    || !hasSpaceModules
    || !hasIntegrityTriggers;
}

function createSchemaMigrationBackup(database, dataDirectory) {
  const backupDirectory = path.join(dataDirectory, "backups");
  fs.mkdirSync(backupDirectory, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const backupPath = path.join(backupDirectory, `seqra-pre-schema-${stamp}.sqlite`);
  const escapedPath = backupPath.replace(/'/g, "''");

  // VACUUM INTO creates a consistent SQLite snapshot even while WAL is enabled.
  database.exec(`VACUUM INTO '${escapedPath}'`);
  if (!fs.existsSync(backupPath) || fs.statSync(backupPath).size === 0) {
    throw new Error(`Schema migration backup failed: ${backupPath}`);
  }
  return backupPath;
}

function tableExists(database, name) {
  return Boolean(database.prepare(
    "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1"
  ).get(name));
}

function tableColumns(database, table) {
  if (!tableExists(database, table)) return new Set();
  return new Set(database.prepare(`PRAGMA table_info(${table})`).all().map((column) => column.name));
}

function getDatabase() {
  if (!db) {
    throw new Error("Database not initialized. Call openDatabase() first.");
  }
  return db;
}

module.exports = { openDatabase, getDatabase, requiresSchemaMigration };
