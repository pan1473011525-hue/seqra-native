const crypto = require("node:crypto");

const SCHEMA_VERSION = 8;
const MIN_SYNC_PROTOCOL_VERSION = 5;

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
      icon        TEXT NOT NULL DEFAULT 'folder',
      status      TEXT NOT NULL DEFAULT 'active',
      created_by  TEXT,
      created_at  TEXT NOT NULL,
      updated_at  TEXT NOT NULL,
      deleted_at  TEXT,
      version     INTEGER NOT NULL DEFAULT 1,
      last_modified_by TEXT,
      sync_status TEXT NOT NULL DEFAULT 'synced'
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
      status           TEXT NOT NULL,
      priority         TEXT NOT NULL,
      note_color       TEXT NOT NULL,
      owner_id         TEXT NOT NULL,
      owner_name       TEXT NOT NULL,
      project_id       TEXT,
      space_module_id  TEXT,
      cycle_id         TEXT,
      parent_task_id   TEXT,
      step_order       REAL NOT NULL DEFAULT 0,
      start_date       TEXT NOT NULL,
      due_date         TEXT NOT NULL,
      created_at       TEXT NOT NULL,
      updated_at       TEXT NOT NULL,
      deleted_at       TEXT,
      version          INTEGER NOT NULL DEFAULT 1,
      last_modified_by TEXT,
      sync_status      TEXT NOT NULL DEFAULT 'synced',
      sort_order       REAL NOT NULL DEFAULT 0,
      started_at       TEXT,
      completed_at     TEXT
    );

    CREATE TABLE IF NOT EXISTS space_modules (
      id         TEXT PRIMARY KEY,
      project_id TEXT NOT NULL,
      name       TEXT NOT NULL,
      sort_order REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      version INTEGER NOT NULL DEFAULT 1,
      last_modified_by TEXT,
      sync_status TEXT NOT NULL DEFAULT 'synced',
      FOREIGN KEY(project_id) REFERENCES projects(id)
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
      public_key  TEXT,
      public_key_format TEXT NOT NULL DEFAULT 'p256-raw',
      last_seen_at TEXT,
      created_at  TEXT NOT NULL,
      revoked_at  TEXT
    );

    CREATE TABLE IF NOT EXISTS request_nonces (
      device_id        TEXT NOT NULL,
      nonce            TEXT NOT NULL,
      request_timestamp INTEGER NOT NULL,
      expires_at       INTEGER NOT NULL,
      PRIMARY KEY (device_id, nonce)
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

/** Creates v3 integrity triggers only after legacy columns have been migrated. */
function createIntegrityTriggers(db) {
  db.exec(`
    CREATE TRIGGER IF NOT EXISTS seqra_tasks_validate_insert
    BEFORE INSERT ON tasks
    BEGIN
      SELECT CASE WHEN NEW.space_module_id IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM space_modules WHERE id = NEW.space_module_id AND deleted_at IS NULL)
        THEN RAISE(ABORT, 'Space Module 不存在或已删除') END;
      SELECT CASE WHEN NEW.space_module_id IS NOT NULL
        AND COALESCE(NEW.project_id, '') != COALESCE((SELECT project_id FROM space_modules WHERE id = NEW.space_module_id), '')
        THEN RAISE(ABORT, 'Space Module 必须属于任务所属 Space') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL AND NEW.parent_task_id = NEW.id
        THEN RAISE(ABORT, 'Task Step 不能指向自身') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND deleted_at IS NULL)
        THEN RAISE(ABORT, '父任务不存在或已删除') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
        AND EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND parent_task_id IS NOT NULL)
        THEN RAISE(ABORT, 'Seqra 2.0 仅支持一层 Task Step') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
        AND (COALESCE(NEW.project_id, '') != COALESCE((SELECT project_id FROM tasks WHERE id = NEW.parent_task_id), '')
          OR COALESCE(NEW.space_module_id, '') != COALESCE((SELECT space_module_id FROM tasks WHERE id = NEW.parent_task_id), ''))
        THEN RAISE(ABORT, 'Task Step 必须继承父任务所属 Space 与 Module') END;
    END;

    CREATE TRIGGER IF NOT EXISTS seqra_tasks_validate_update
    BEFORE UPDATE OF project_id, space_module_id, parent_task_id ON tasks
    BEGIN
      SELECT CASE WHEN NEW.space_module_id IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM space_modules WHERE id = NEW.space_module_id AND deleted_at IS NULL)
        THEN RAISE(ABORT, 'Space Module 不存在或已删除') END;
      SELECT CASE WHEN NEW.space_module_id IS NOT NULL
        AND COALESCE(NEW.project_id, '') != COALESCE((SELECT project_id FROM space_modules WHERE id = NEW.space_module_id), '')
        THEN RAISE(ABORT, 'Space Module 必须属于任务所属 Space') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL AND NEW.parent_task_id = NEW.id
        THEN RAISE(ABORT, 'Task Step 不能指向自身') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND deleted_at IS NULL)
        THEN RAISE(ABORT, '父任务不存在或已删除') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
        AND EXISTS (SELECT 1 FROM tasks WHERE id = NEW.parent_task_id AND parent_task_id IS NOT NULL)
        THEN RAISE(ABORT, 'Seqra 2.0 仅支持一层 Task Step') END;
      SELECT CASE WHEN NEW.parent_task_id IS NOT NULL
        AND (COALESCE(NEW.project_id, '') != COALESCE((SELECT project_id FROM tasks WHERE id = NEW.parent_task_id), '')
          OR COALESCE(NEW.space_module_id, '') != COALESCE((SELECT space_module_id FROM tasks WHERE id = NEW.parent_task_id), ''))
        THEN RAISE(ABORT, 'Task Step 必须继承父任务所属 Space 与 Module') END;
    END;

    CREATE TRIGGER IF NOT EXISTS seqra_tasks_cascade_parent_trash
    AFTER UPDATE OF deleted_at ON tasks
    WHEN OLD.parent_task_id IS NULL AND NEW.deleted_at IS NOT OLD.deleted_at
    BEGIN
      UPDATE tasks
      SET deleted_at = NEW.deleted_at,
          updated_at = NEW.updated_at,
          version = version + 1,
          last_modified_by = NEW.last_modified_by
      WHERE parent_task_id = NEW.id
        AND ((NEW.deleted_at IS NULL AND deleted_at IS NOT NULL)
          OR (NEW.deleted_at IS NOT NULL AND deleted_at IS NULL));
    END;
  `);
}

/**
 * Creates all indexes. These are IF NOT EXISTS so they are idempotent.
 */
function createIndexes(db) {
  db.exec(`
    CREATE INDEX IF NOT EXISTS idx_tasks_owner_id     ON tasks(owner_id);
    CREATE INDEX IF NOT EXISTS idx_tasks_project_id   ON tasks(project_id);
    CREATE INDEX IF NOT EXISTS idx_tasks_space_module ON tasks(space_module_id, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_parent_order ON tasks(parent_task_id, step_order, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_dates        ON tasks(start_date, due_date);
    CREATE INDEX IF NOT EXISTS idx_tasks_updated_at   ON tasks(updated_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_deleted_at   ON tasks(deleted_at);
    CREATE INDEX IF NOT EXISTS idx_tasks_sync_status  ON tasks(sync_status);
    CREATE INDEX IF NOT EXISTS idx_sync_events_entity ON sync_events(entity_type, entity_id);
    CREATE INDEX IF NOT EXISTS idx_sync_events_created_at ON sync_events(created_at);
    CREATE INDEX IF NOT EXISTS idx_sync_events_user_device ON sync_events(user_id, device_id);
    CREATE INDEX IF NOT EXISTS idx_project_members_user_id ON project_members(user_id);
    CREATE INDEX IF NOT EXISTS idx_devices_user_id    ON devices(user_id);
    CREATE INDEX IF NOT EXISTS idx_request_nonces_expiry ON request_nonces(expires_at);
    CREATE INDEX IF NOT EXISTS idx_daily_placements_date ON daily_task_placements(date, deleted_at);
    CREATE INDEX IF NOT EXISTS idx_daily_placements_task_date ON daily_task_placements(date, task_id);
    CREATE INDEX IF NOT EXISTS idx_space_modules_project ON space_modules(project_id, sort_order, deleted_at);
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
    "ALTER TABLE tasks ADD COLUMN space_module_id TEXT",
    "ALTER TABLE tasks ADD COLUMN cycle_id TEXT",
    "ALTER TABLE tasks ADD COLUMN parent_task_id TEXT",
    "ALTER TABLE tasks ADD COLUMN step_order REAL NOT NULL DEFAULT 0",
    "ALTER TABLE tasks ADD COLUMN started_at TEXT",
    "ALTER TABLE tasks ADD COLUMN completed_at TEXT",
    "ALTER TABLE projects ADD COLUMN version INTEGER NOT NULL DEFAULT 1",
    "ALTER TABLE projects ADD COLUMN last_modified_by TEXT",
    "ALTER TABLE projects ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'synced'",
    "ALTER TABLE projects ADD COLUMN icon TEXT NOT NULL DEFAULT 'folder'",
    "ALTER TABLE space_modules ADD COLUMN version INTEGER NOT NULL DEFAULT 1",
    "ALTER TABLE space_modules ADD COLUMN last_modified_by TEXT",
    "ALTER TABLE space_modules ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'synced'",
    "ALTER TABLE devices ADD COLUMN public_key TEXT",
    "ALTER TABLE devices ADD COLUMN public_key_format TEXT NOT NULL DEFAULT 'p256-raw'",
    "ALTER TABLE devices ADD COLUMN revoked_at TEXT",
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
  upsertMeta.run("minimum_sync_protocol_version", String(MIN_SYNC_PROTOCOL_VERSION), now);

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
 * Runs full schema initialization: tables → migrations → integrity → indexes → default data.
 * Idempotent — safe to call on every server start.
 */
function initializeSchema(db) {
  createTables(db);
  runMigrations(db);
  createIntegrityTriggers(db);
  createIndexes(db);
  seedDefaultData(db);
}

module.exports = { initializeSchema, SCHEMA_VERSION, MIN_SYNC_PROTOCOL_VERSION };
