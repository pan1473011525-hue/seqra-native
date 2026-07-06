const crypto = require("node:crypto");

const SCHEMA_VERSION = 2;

/**
 * Creates all application tables if they do not already exist.
 * Idempotent — only creates missing tables.
 */
function createTables(db) {
  db.exec(`
    CREATE TABLE IF NOT EXISTS server_meta (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS users (
      id            TEXT PRIMARY KEY,
      display_name  TEXT NOT NULL,
      role          TEXT NOT NULL DEFAULT 'member',
      password_hash TEXT,
      is_active     INTEGER NOT NULL DEFAULT 1,
      created_at    TEXT NOT NULL,
      updated_at    TEXT NOT NULL,
      deleted_at    TEXT
    );

    CREATE TABLE IF NOT EXISTS projects (
      id          TEXT PRIMARY KEY,
      name        TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      status      TEXT NOT NULL DEFAULT 'active',
      created_by  TEXT,
      created_at  TEXT NOT NULL,
      updated_at  TEXT NOT NULL,
      deleted_at  TEXT
    );

    CREATE TABLE IF NOT EXISTS project_members (
      project_id TEXT NOT NULL,
      user_id    TEXT NOT NULL,
      role       TEXT NOT NULL DEFAULT 'member',
      created_at TEXT NOT NULL,
      PRIMARY KEY (project_id, user_id)
    );

    CREATE TABLE IF NOT EXISTS modules (
      id         TEXT PRIMARY KEY,
      name       TEXT NOT NULL UNIQUE,
      sort_order REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    );

    CREATE TABLE IF NOT EXISTS tasks (
      id               TEXT PRIMARY KEY,
      title            TEXT NOT NULL,
      description      TEXT NOT NULL DEFAULT '',
      module           TEXT NOT NULL,
      status           TEXT NOT NULL,
      priority         TEXT NOT NULL,
      note_color       TEXT NOT NULL,
      owner_id         TEXT NOT NULL,
      owner_name       TEXT NOT NULL,
      project_id       TEXT,
      start_date       TEXT NOT NULL,
      due_date         TEXT NOT NULL,
      created_at       TEXT NOT NULL,
      updated_at       TEXT NOT NULL,
      deleted_at       TEXT,
      version          INTEGER NOT NULL DEFAULT 1,
      last_modified_by TEXT,
      sync_status      TEXT NOT NULL DEFAULT 'synced',
      sort_order       REAL NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS sync_events (
      id           TEXT PRIMARY KEY,
      entity_type  TEXT NOT NULL,
      entity_id    TEXT NOT NULL,
      operation    TEXT NOT NULL,
      user_id      TEXT,
      device_id    TEXT,
      payload_json TEXT NOT NULL,
      created_at   TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS devices (
      id          TEXT PRIMARY KEY,
      user_id     TEXT,
      device_name TEXT NOT NULL,
      platform    TEXT NOT NULL,
      last_seen_at TEXT,
      created_at  TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS daily_task_placements (
      id         TEXT PRIMARY KEY,
      date       TEXT NOT NULL,
      task_id    TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      UNIQUE(date, task_id)
    );
  `);
}

/**
 * Creates all indexes. These are IF NOT EXISTS so they are idempotent.
 */
function createIndexes(db) {
  db.exec(`
    CREATE INDEX IF NOT EXISTS idx_tasks_owner_id     ON tasks(owner_id);
    CREATE INDEX IF NOT EXISTS idx_tasks_project_id   ON tasks(project_id);
    CREATE INDEX IF NOT EXISTS idx_tasks_dates        ON tasks(start_date, due_date);
    CREATE INDEX IF NOT EXISTS idx_tasks_updated_at   ON tasks(updated_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_deleted_at   ON tasks(deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_sync_status  ON tasks(sync_status);
    CREATE INDEX IF NOT EXISTS idx_sync_events_entity ON sync_events(entity_type, entity_id);
    CREATE INDEX IF NOT EXISTS idx_sync_events_created_at ON sync_events(created_at);
    CREATE INDEX IF NOT EXISTS idx_sync_events_user_device ON sync_events(user_id, device_id);
    CREATE INDEX IF NOT EXISTS idx_project_members_user_id ON project_members(user_id);
    CREATE INDEX IF NOT EXISTS idx_devices_user_id    ON devices(user_id);
    CREATE INDEX IF NOT EXISTS idx_daily_placements_date ON daily_task_placements(date, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_daily_placements_task_date ON daily_task_placements(date, task_id);
  `);
}

function runMigrations(db) {
  const migrations = [
    "ALTER TABLE users ADD COLUMN role TEXT NOT NULL DEFAULT 'member'",
    "ALTER TABLE users ADD COLUMN password_hash TEXT",
    "ALTER TABLE users ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1",
    "ALTER TABLE users ADD COLUMN deleted_at TEXT",
    "ALTER TABLE projects ADD COLUMN status TEXT NOT NULL DEFAULT 'active'",
    "ALTER TABLE projects ADD COLUMN created_by TEXT",
    "ALTER TABLE tasks ADD COLUMN version INTEGER NOT NULL DEFAULT 1",
    "ALTER TABLE tasks ADD COLUMN last_modified_by TEXT",
    "ALTER TABLE tasks ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'synced'",
    "ALTER TABLE tasks ADD COLUMN sort_order REAL NOT NULL DEFAULT 0",
  ];

  for (const sql of migrations) {
    try {
      db.exec(sql);
    } catch (err) {
      if (!String(err.message || "").includes("duplicate column name")) {
        throw err;
      }
    }
  }
}

/**
 * Seeds default data if it does not already exist. Idempotent.
 */
function seedDefaultData(db) {
  const now = new Date().toISOString();

  const upsertMeta = db.prepare(`
    INSERT INTO server_meta (key, value, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(key) DO UPDATE SET
      value = excluded.value,
      updated_at = excluded.updated_at;
  `);

  upsertMeta.run("schema_version", String(SCHEMA_VERSION), now);

  const existingId = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("server_id");
  if (!existingId) {
    upsertMeta.run("server_id", crypto.randomUUID(), now);
  }

  const existingCreatedAt = db.prepare("SELECT value FROM server_meta WHERE key = ?").get("created_at");
  if (!existingCreatedAt) {
    upsertMeta.run("created_at", now, now);
  }

  const upsertUser = db.prepare(`
    INSERT INTO users (id, display_name, role, is_active, created_at, updated_at)
    VALUES (?, ?, ?, 1, ?, ?)
    ON CONFLICT(id) DO NOTHING;
  `);
  upsertUser.run("local_user", "我", "owner", now, now);

  const defaultModules = [
    "内容生产",
    "客户交付",
    "运营管理",
    "效率工具",
    "其他",
  ];

  const upsertModule = db.prepare(`
    INSERT INTO modules (id, name, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?)
    ON CONFLICT(name) DO NOTHING;
  `);

  defaultModules.forEach((name, index) => {
    upsertModule.run(
      crypto.randomUUID(),
      name,
      (index + 1) * 10,
      now,
      now
    );
  });
}

/**
 * Runs full schema initialization: tables → indexes → default data.
 * Idempotent — safe to call on every server start.
 */
function initializeSchema(db) {
  createTables(db);
  runMigrations(db);
  createIndexes(db);
  seedDefaultData(db);
}

module.exports = { initializeSchema, SCHEMA_VERSION };
