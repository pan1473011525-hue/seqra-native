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
             owner_id, owner_name, project_id, start_date, due_date,
             created_at, updated_at, deleted_at, version, last_modified_by,
             sync_status, sort_order
      FROM tasks
      ${where}
      ORDER BY updated_at DESC, sort_order ASC
    `)
    .all(...params);

  res.json(okList(rows));
});

module.exports = router;
