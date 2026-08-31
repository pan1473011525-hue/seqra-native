#!/usr/bin/env node

// Isolated Schema v3 migration check. It verifies the server snapshots a
// legacy database before adding Space / Task Step columns and commits a usable
// v2 schema without touching the user's actual LAN-server database.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const Database = require("better-sqlite3");

const tempHome = fs.mkdtempSync(path.join(os.tmpdir(), "seqra-v2-migration-"));
process.env.HOME = tempHome;

const { DB_PATH } = require("../src/config");
const dataDirectory = path.dirname(DB_PATH);
fs.mkdirSync(dataDirectory, { recursive: true });

// Simulate the pre-v2 server schema: existing Task data but no Space Module or
// Task Step columns, and schema_version 1.
const legacy = new Database(DB_PATH);
legacy.exec(`
  CREATE TABLE server_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at TEXT NOT NULL);
  CREATE TABLE tasks (
    id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
    module TEXT NOT NULL, status TEXT NOT NULL, priority TEXT NOT NULL,
    note_color TEXT NOT NULL, owner_id TEXT NOT NULL, owner_name TEXT NOT NULL,
    project_id TEXT, start_date TEXT NOT NULL, due_date TEXT NOT NULL,
    created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT,
    version INTEGER NOT NULL DEFAULT 1, last_modified_by TEXT, sync_status TEXT NOT NULL DEFAULT 'synced',
    sort_order REAL NOT NULL DEFAULT 0
  );
`);
legacy.prepare("INSERT INTO server_meta (key, value, updated_at) VALUES ('schema_version', '1', ?)").run(new Date().toISOString());
legacy.prepare(`INSERT INTO tasks
  (id, title, description, module, status, priority, note_color, owner_id, owner_name, start_date, due_date, created_at, updated_at)
  VALUES (?, ?, '', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
  .run("legacy-task", "Legacy Task", "内容生产", "推进中", "高", "paper", "local_user", "我", "2026-07-16", "2026-07-18", "2026-07-16T00:00:00.000Z", "2026-07-16T00:00:00.000Z");
legacy.close();

const { openDatabase } = require("../src/db");

try {
  const migrated = openDatabase();
  const taskColumns = new Set(migrated.prepare("PRAGMA table_info(tasks)").all().map((column) => column.name));
  assert(taskColumns.has("parent_task_id"));
  assert(taskColumns.has("step_order"));
  assert(taskColumns.has("space_module_id"));
  assert.equal(migrated.prepare("SELECT value FROM server_meta WHERE key = 'schema_version'").pluck().get(), "8");
  assert(taskColumns.has("cycle_id"));
  assert(taskColumns.has("started_at"));
  assert(taskColumns.has("completed_at"));
  assert.equal(migrated.prepare("SELECT title FROM tasks WHERE id = 'legacy-task'").pluck().get(), "Legacy Task");
  assert.equal(migrated.prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'space_modules'").pluck().get(), 1);
  assert.equal(migrated.prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'request_nonces'").pluck().get(), 1);

  assert.equal(migrated.prepare("SELECT COUNT(*) FROM sqlite_master WHERE type = 'trigger' AND name IN ('seqra_tasks_validate_insert', 'seqra_tasks_validate_update')").pluck().get(), 2);

  const insertTask = migrated.prepare(`
    INSERT INTO tasks (
      id, title, description, module, status, priority, note_color,
      owner_id, owner_name, project_id, space_module_id, parent_task_id, step_order,
      start_date, due_date, created_at, updated_at
    ) VALUES (
      @id, @title, '', '内容生产', '待开始', '中', 'paper',
      'local_user', '我', NULL, NULL, @parentTaskID, @stepOrder,
      '2026-07-16', '2026-07-18', '2026-07-16T00:00:00.000Z', '2026-07-16T00:00:00.000Z'
    )
  `);
  insertTask.run({ id: "parent-task", title: "Parent", parentTaskID: null, stepOrder: 0 });
  insertTask.run({ id: "child-step", title: "Step", parentTaskID: "parent-task", stepOrder: 10 });
  assert.throws(
    () => insertTask.run({ id: "grandchild-step", title: "Nested", parentTaskID: "child-step", stepOrder: 10 }),
    /仅支持一层 Task Step/
  );
  assert.throws(
    () => migrated.prepare("UPDATE tasks SET parent_task_id = id WHERE id = ?").run("parent-task"),
    /不能指向自身/
  );

  const backups = fs.readdirSync(path.join(dataDirectory, "backups")).filter((name) => name.startsWith("seqra-pre-schema-") && name.endsWith(".sqlite"));
  assert.equal(backups.length, 1);
  const snapshot = new Database(path.join(dataDirectory, "backups", backups[0]), { readonly: true });
  assert.equal(snapshot.prepare("SELECT title FROM tasks WHERE id = 'legacy-task'").pluck().get(), "Legacy Task");
  assert.equal(snapshot.prepare("PRAGMA table_info(tasks)").all().some((column) => column.name === "parent_task_id"), false);
  snapshot.close();
  migrated.close();
  console.log("Seqra v2 migration verification passed.");
} finally {
  fs.rmSync(tempHome, { recursive: true, force: true });
}
