const { Router } = require("express");
const { getDatabase } = require("../db");
const { SERVICE_NAME, VERSION, API_VERSION } = require("../config");

const router = Router();

// ── helpers ──────────────────────────────────────────────

function ok(data) {
  return { ok: true, data };
}

function okList(rows) {
  return { ok: true, data: rows, count: rows.length };
}

function fail(code, message, status = 500) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  throw err;
}

function optionalInt(value, name) {
  if (value === undefined || value === "") return undefined;
  const n = parseInt(value, 10);
  if (isNaN(n)) fail("INVALID_QUERY_PARAM", `${name} 必须是整数`, 400);
  return n;
}

function optionalString(value, name) {
  if (value === undefined || value.trim() === "") return undefined;
  return value.trim();
}

// ── GET /api/v1/bootstrap ────────────────────────────────

router.get("/api/v1/bootstrap", (_req, res) => {
  const db = getDatabase();

  const meta = db
    .prepare("SELECT key, value FROM server_meta")
    .all()
    .reduce((acc, row) => {
      acc[row.key] = row.value;
      return acc;
    }, {});

  const counts = {
    users: db.prepare("SELECT COUNT(*) AS c FROM users WHERE deleted_at IS NULL").get().c,
    modules: db.prepare("SELECT COUNT(*) AS c FROM modules WHERE deleted_at IS NULL").get().c,
    projects: db.prepare("SELECT COUNT(*) AS c FROM projects WHERE deleted_at IS NULL").get().c,
    spaceModules: db.prepare("SELECT COUNT(*) AS c FROM space_modules WHERE deleted_at IS NULL").get().c,
    tasks: db.prepare("SELECT COUNT(*) AS c FROM tasks WHERE deleted_at IS NULL").get().c,
  };

  res.json(ok({
    server: {
      service: SERVICE_NAME,
      version: VERSION,
      apiVersion: API_VERSION,
      serverId: meta.server_id || null,
      schemaVersion: meta.schema_version || null,
      time: new Date().toISOString(),
    },
    defaults: {
      currentUserId: "local_user",
    },
    counts,
  }));
});

// ── GET /api/v1/users ────────────────────────────────────

router.get("/api/v1/users", (_req, res) => {
  const db = getDatabase();

  const rows = db
    .prepare(`
      SELECT id, display_name, role, is_active, created_at, updated_at
      FROM users
      WHERE deleted_at IS NULL
      ORDER BY created_at ASC
    `)
    .all();

  res.json(okList(rows));
});

// ── GET /api/v1/modules ──────────────────────────────────

router.get("/api/v1/modules", (_req, res) => {
  const db = getDatabase();

  const rows = db
    .prepare(`
      SELECT id, name, sort_order, created_at, updated_at
      FROM modules
      WHERE deleted_at IS NULL
      ORDER BY sort_order ASC, name ASC
    `)
    .all();

  res.json(okList(rows));
});

// ── GET /api/v1/projects ─────────────────────────────────

router.get("/api/v1/projects", (_req, res) => {
  const db = getDatabase();

  const rows = db
    .prepare(`
      SELECT id, name, description, status, created_by, created_at, updated_at
      FROM projects
      WHERE deleted_at IS NULL
      ORDER BY updated_at DESC
    `)
    .all();

  res.json(okList(rows));
});

// Product name: Space. The projects table remains the physical source of truth.
router.get("/api/v1/spaces", (_req, res) => {
  const db = getDatabase();
  const rows = db.prepare(`
    SELECT id, name, description, status, created_by, created_at, updated_at, deleted_at
    FROM projects
    ORDER BY updated_at DESC
  `).all();
  res.json(okList(rows));
});

router.get("/api/v1/space-modules", (req, res) => {
  const db = getDatabase();
  const projectId = optionalString(req.query.projectId, "projectId");
  const rows = db.prepare(`
    SELECT id, project_id, name, sort_order, created_at, updated_at, deleted_at
    FROM space_modules
    ${projectId ? "WHERE project_id = ?" : ""}
    ORDER BY sort_order ASC, name ASC
  `).all(...(projectId ? [projectId] : []));
  res.json(okList(rows));
});

// ── GET /api/v1/tasks ────────────────────────────────────

router.get("/api/v1/tasks", (req, res) => {
  const db = getDatabase();

  const includeDeleted = req.query.includeDeleted === "1";
  const ownerId = optionalString(req.query.ownerId, "ownerId");
  const projectId = optionalString(req.query.projectId, "projectId");
  const updatedSince = optionalString(req.query.updatedSince, "updatedSince");

  if (updatedSince !== undefined && isNaN(Date.parse(updatedSince))) {
    fail("INVALID_QUERY_PARAM", "updatedSince 必须是有效的 ISO 日期", 400);
  }

  const conditions = [];
  const params = [];

  if (!includeDeleted) {
    conditions.push("deleted_at IS NULL");
  }

  if (ownerId) {
    conditions.push("owner_id = ?");
    params.push(ownerId);
  }

  if (projectId) {
    conditions.push("project_id = ?");
    params.push(projectId);
  }

  if (updatedSince) {
    conditions.push("updated_at >= ?");
    params.push(updatedSince);
  }

  const where = conditions.length > 0
    ? "WHERE " + conditions.join(" AND ")
    : "";

  const rows = db
    .prepare(`
      SELECT id, title, description, module, status, priority, note_color,
             owner_id, owner_name, project_id, space_module_id, parent_task_id, step_order, start_date, due_date,
             created_at, updated_at, deleted_at, version, last_modified_by,
             sync_status, sort_order
      FROM tasks
      ${where}
      ORDER BY updated_at DESC, sort_order ASC
    `)
    .all(...params);

  // Flush WAL so we see writes from the native Mac app
  db.pragma("wal_checkpoint(RESTART)");

  const dailyPlacements = db
    .prepare(`
      SELECT id, date, task_id, sort_order, created_at, updated_at, deleted_at
      FROM daily_task_placements
      WHERE deleted_at IS NULL
      ORDER BY date, sort_order ASC
    `)
    .all();

  const modules = db
    .prepare(`
      SELECT id, name, sort_order, created_at, updated_at, deleted_at
      FROM modules
      WHERE deleted_at IS NULL
      ORDER BY sort_order ASC
    `)
    .all();

  res.json({ ...okList(rows), daily_task_placements: dailyPlacements, modules: modules });
});

// ── GET /api/v1/daily-task-placements ─────────────────────

router.get("/api/v1/daily-task-placements", (_req, res) => {
  const rows = getDatabase().prepare(`
    SELECT id, date, task_id, sort_order, created_at, updated_at, deleted_at
    FROM daily_task_placements
    ORDER BY date ASC, sort_order ASC
  `).all();
  res.json(okList(rows));
});

// ── POST /api/v1/daily-task-placements ────────────────────

router.post("/api/v1/daily-task-placements", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();
  const crypto = require("node:crypto");

  const date = requiredString(req.body.date, "date");
  const taskId = requiredString(req.body.task_id, "task_id");

  // Verify the referenced task exists
  const task = db.prepare("SELECT id FROM tasks WHERE id = ?").get(taskId);
  if (!task) {
    fail("NOT_FOUND", `任务不存在: ${taskId}`, 404);
  }

  // Check for existing placement (including soft-deleted)
  const existing = db.prepare(
    "SELECT * FROM daily_task_placements WHERE date = ? AND task_id = ?"
  ).get(date, taskId);

  if (existing) {
    if (existing.deleted_at === null) {
      // Already active — return existing
      return res.json(ok(existing));
    }
    // Restore soft-deleted placement
    const maxSort = db.prepare(
      "SELECT COALESCE(MAX(sort_order), 0) AS m FROM daily_task_placements WHERE date = ? AND deleted_at IS NULL"
    ).get(date).m;

    db.prepare(`
      UPDATE daily_task_placements
      SET deleted_at = NULL, updated_at = ?, sort_order = ?
      WHERE id = ?
    `).run(now, maxSort + 1, existing.id);

    const restored = db.prepare("SELECT * FROM daily_task_placements WHERE id = ?").get(existing.id);
    return res.status(200).json(ok(restored));
  }

  // New placement
  // Desktop generates an id locally before it is synced so future remove/reorder
  // mutations can safely target the same independent Daily Focus relation.
  const id = typeof req.body.id === "string" && req.body.id.trim() ? req.body.id.trim() : crypto.randomUUID();
  const maxSort = db.prepare(
    "SELECT COALESCE(MAX(sort_order), 0) AS m FROM daily_task_placements WHERE date = ? AND deleted_at IS NULL"
  ).get(date).m;

  try {
    db.prepare(`
      INSERT INTO daily_task_placements (id, date, task_id, sort_order, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?)
    `).run(id, date, taskId, maxSort + 1, now, now);
  } catch (err) {
    if (String(err.message || "").includes("UNIQUE constraint failed")) {
      fail("DUPLICATE", "该任务已在今日任务中", 409);
    }
    throw err;
  }

  const placement = db.prepare("SELECT * FROM daily_task_placements WHERE id = ?").get(id);
  res.status(201).json(ok(placement));
});

// ── DELETE /api/v1/daily-task-placements/:id ───────────────

router.delete("/api/v1/daily-task-placements/:id", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();
  const id = req.params.id;

  const existing = db.prepare("SELECT * FROM daily_task_placements WHERE id = ?").get(id);
  if (!existing) {
    fail("NOT_FOUND", `今日任务不存在: ${id}`, 404);
  }
  if (existing.deleted_at !== null) {
    // Already deleted — idempotent
    return res.json(ok(existing));
  }

  db.prepare(`
    UPDATE daily_task_placements SET deleted_at = ?, updated_at = ?
    WHERE id = ?
  `).run(now, now, id);

  const updated = db.prepare("SELECT * FROM daily_task_placements WHERE id = ?").get(id);
  res.json(ok(updated));
});

// ── PATCH /api/v1/daily-task-placements/reorder ────────────

router.patch("/api/v1/daily-task-placements/reorder", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();

  const date = requiredString(req.body.date, "date");
  const items = req.body.items;
  if (!Array.isArray(items) || items.length === 0) {
    fail("MISSING_FIELD", "items 不能为空", 400);
  }

  const txn = db.transaction(() => {
    for (const item of items) {
      if (!item.id || typeof item.sort_order !== "number") {
        fail("INVALID_FIELD", "每项必须包含 id 和 sort_order", 400);
      }
      const placement = db.prepare(
        "SELECT * FROM daily_task_placements WHERE id = ? AND date = ? AND deleted_at IS NULL"
      ).get(item.id, date);
      if (!placement) {
        fail("NOT_FOUND", `今日任务不存在或不属于该日期: ${item.id}`, 404);
      }
      db.prepare(`
        UPDATE daily_task_placements SET sort_order = ?, updated_at = ?
        WHERE id = ?
      `).run(item.sort_order, now, item.id);
    }
  });

  txn();
  res.json(ok({ date, updatedCount: items.length }));
});

// ── POST /api/v1/tasks ───────────────────────────────────

function requiredString(value, name) {
  if (value === undefined || value === null || String(value).trim() === "") {
    fail("MISSING_FIELD", `${name} 不能为空`, 400);
  }
  return String(value).trim();
}

function normalizeDay(value, fallback) {
  const raw = value === undefined || value === null ? "" : String(value).trim();
  if (!raw) return fallback;
  if (/^\d{4}-\d{2}-\d{2}$/.test(raw)) return raw;

  const parsed = new Date(raw);
  if (!Number.isNaN(parsed.getTime())) {
    return parsed.toISOString().slice(0, 10);
  }
  return fallback;
}

function requiredDay(value, name) {
  const s = requiredString(value, name);
  const day = normalizeDay(s);
  if (!day) {
    fail("INVALID_FIELD", `${name} 必须是有效的日期`, 400);
  }
  return day;
}

function recordSyncEvent(db, entityType, entityId, operation, userId, deviceId, payload) {
  const crypto = require("node:crypto");
  db.prepare(`
    INSERT INTO sync_events (id, entity_type, entity_id, operation, user_id, device_id, payload_json, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    crypto.randomUUID(),
    entityType,
    entityId,
    operation,
    userId || null,
    deviceId || null,
    JSON.stringify(payload),
    new Date().toISOString()
  );
}

router.post("/api/v1/tasks", (req, res) => {
  const db = getDatabase();
  const crypto = require("node:crypto");
  const now = new Date().toISOString();

  const title = requiredString(req.body.title, "title");
  const module = requiredString(req.body.module, "module");
  const status = requiredString(req.body.status, "status");
  const priority = requiredString(req.body.priority, "priority");
  const noteColor = requiredString(req.body.note_color, "note_color");
  const ownerId = requiredString(req.body.owner_id, "owner_id");
  const ownerName = requiredString(req.body.owner_name, "owner_name");
  const startDate = requiredDay(req.body.start_date, "start_date");
  const dueDate = requiredDay(req.body.due_date, "due_date");

  const id = req.body.id || crypto.randomUUID();
  const description = (req.body.description || "").trim();
  const projectId = (req.body.project_id || "").trim() || null;
  const sortOrder = typeof req.body.sort_order === "number" ? req.body.sort_order : 0;
  const userId = (req.body.last_modified_by || "").trim() || null;
  const deviceId = (req.body.device_id || "").trim() || null;

  const existing = db.prepare("SELECT id FROM tasks WHERE id = ?").get(id);
  if (existing) {
    fail("DUPLICATE_ID", `任务 id 已存在: ${id}`, 409);
  }

  db.prepare(`
    INSERT INTO tasks (id, title, description, module, status, priority, note_color,
      owner_id, owner_name, project_id, start_date, due_date,
      created_at, updated_at, version, last_modified_by, sync_status, sort_order)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, 'synced', ?)
  `).run(id, title, description, module, status, priority, noteColor,
    ownerId, ownerName, projectId, startDate, dueDate,
    now, now, userId, sortOrder);

  const task = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
  recordSyncEvent(db, "task", id, "create", userId, deviceId, task);
  res.status(201).json(ok(task));
});

// ── PUT /api/v1/tasks/:id ─────────────────────────────────

router.put("/api/v1/tasks/:id", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();
  const id = req.params.id;

  const existing = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
  if (!existing) {
    fail("NOT_FOUND", `任务不存在: ${id}`, 404);
  }

  const clientVersion = typeof req.body.version === "number" ? req.body.version : undefined;
  if (clientVersion !== undefined && clientVersion !== existing.version) {
    fail("VERSION_CONFLICT",
      `版本冲突: 客户端 version=${clientVersion}, 服务端 version=${existing.version}`, 409);
  }

  const title = optionalString(req.body.title, "title") ?? existing.title;
  const description = req.body.description !== undefined ? String(req.body.description).trim() : existing.description;
  const module = optionalString(req.body.module, "module") ?? existing.module;
  const status = optionalString(req.body.status, "status") ?? existing.status;
  const priority = optionalString(req.body.priority, "priority") ?? existing.priority;
  const noteColor = optionalString(req.body.note_color, "note_color") ?? existing.note_color;
  const ownerId = optionalString(req.body.owner_id, "owner_id") ?? existing.owner_id;
  const ownerName = optionalString(req.body.owner_name, "owner_name") ?? existing.owner_name;
  const projectId = req.body.project_id !== undefined
    ? ((req.body.project_id || "").trim() || null)
    : existing.project_id;
  const startDate = normalizeDay(optionalString(req.body.start_date, "start_date"), existing.start_date);
  const dueDate = normalizeDay(optionalString(req.body.due_date, "due_date"), existing.due_date);
  const sortOrder = typeof req.body.sort_order === "number" ? req.body.sort_order : existing.sort_order;
  const deletedAt = req.body.deleted_at !== undefined
    ? (req.body.deleted_at ? String(req.body.deleted_at).trim() : null)
    : existing.deleted_at;
  const userId = (req.body.last_modified_by || "").trim() || null;
  const deviceId = (req.body.device_id || "").trim() || null;

  const newVersion = existing.version + 1;

  db.prepare(`
    UPDATE tasks SET
      title = ?, description = ?, module = ?, status = ?, priority = ?, note_color = ?,
      owner_id = ?, owner_name = ?, project_id = ?, start_date = ?, due_date = ?,
      updated_at = ?, version = ?, last_modified_by = ?, deleted_at = ?, sort_order = ?
    WHERE id = ?
  `).run(title, description, module, status, priority, noteColor,
    ownerId, ownerName, projectId, startDate, dueDate,
    now, newVersion, userId, deletedAt, sortOrder, id);

  const updated = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
  recordSyncEvent(db, "task", id, "update", userId, deviceId, updated);
  res.json(ok(updated));
});

// ── DELETE /api/v1/tasks/:id ──────────────────────────────

router.delete("/api/v1/tasks/:id", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();
  const id = req.params.id;

  const existing = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
  if (!existing) {
    fail("NOT_FOUND", `任务不存在: ${id}`, 404);
  }

  const userId = (req.body?.last_modified_by || "").trim() || null;
  const deviceId = (req.body?.device_id || "").trim() || null;
  const newVersion = existing.version + 1;

  db.prepare(`
    UPDATE tasks SET deleted_at = ?, updated_at = ?, version = ?, last_modified_by = ?
    WHERE id = ?
  `).run(now, now, newVersion, userId, id);

  const updated = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
  recordSyncEvent(db, "task", id, "delete", userId, deviceId, updated);
  res.json(ok(updated));
});

// ── POST /api/v1/modules ──────────────────────────────────

router.post("/api/v1/modules", (req, res) => {
  const db = getDatabase();
  const crypto = require("node:crypto");
  const now = new Date().toISOString();

  const name = requiredString(req.body.name, "name").trim();

  const duplicate = db.prepare("SELECT id FROM modules WHERE name = ? AND deleted_at IS NULL").get(name);
  if (duplicate) {
    fail("DUPLICATE_NAME", `模块已存在: ${name}`, 409);
  }

  const id = req.body.id || crypto.randomUUID();
  const sortOrder = typeof req.body.sort_order === "number" ? req.body.sort_order : 0;

  db.prepare(`
    INSERT INTO modules (id, name, sort_order, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?)
  `).run(id, name, sortOrder, now, now);

  const module = db.prepare("SELECT * FROM modules WHERE id = ?").get(id);
  res.status(201).json(ok(module));
});

// ── PUT /api/v1/modules/:id ───────────────────────────────

router.put("/api/v1/modules/:id", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();
  const id = req.params.id;

  const existing = db.prepare("SELECT * FROM modules WHERE id = ?").get(id);
  if (!existing) {
    fail("NOT_FOUND", `模块不存在: ${id}`, 404);
  }

  const name = requiredString(req.body.name, "name").trim();

  const duplicate = db.prepare(
    "SELECT id FROM modules WHERE name = ? AND deleted_at IS NULL AND id != ?"
  ).get(name, id);
  if (duplicate) {
    fail("DUPLICATE_NAME", `模块名已被占用: ${name}`, 409);
  }

  const sortOrder = typeof req.body.sort_order === "number" ? req.body.sort_order : existing.sort_order;

  db.prepare(`
    UPDATE modules SET name = ?, sort_order = ?, updated_at = ? WHERE id = ?
  `).run(name, sortOrder, now, id);

  const updated = db.prepare("SELECT * FROM modules WHERE id = ?").get(id);
  res.json(ok(updated));
});

module.exports = router;
