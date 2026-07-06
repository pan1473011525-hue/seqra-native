const { Router } = require("express");
const crypto = require("node:crypto");
const { getDatabase } = require("../db");

const router = Router();

// ── helpers ──────────────────────────────────────────────

function ok(data) {
  return { ok: true, data };
}

function fail(code, message, status = 500) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  throw err;
}

function recordSyncEvent(db, entityType, entityId, operation, userId, deviceId, payload) {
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

function toPushAccepted(row, status) {
  return {
    id: row.id,
    status,
    version: row.version,
    task: row,
  };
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

// ── POST /api/v1/sync/push ───────────────────────────────
// iOS pushes local changes to server. Each task carries its version for conflict detection.

router.post("/api/v1/sync/push", (req, res) => {
  const db = getDatabase();
  const now = new Date().toISOString();
  const tasks = Array.isArray(req.body.tasks) ? req.body.tasks : [];
  const deviceId = (req.body.deviceId || "").trim() || null;
  const userId = (req.body.userId || "").trim() || "local_user";
  const platform = (req.body.platform || "").trim().toLowerCase();
  const isIOSPush = platform === "ios" || (!!deviceId && deviceId !== "desktop");

  const accepted = [];
  const rejected = [];

  for (const task of tasks) {
    try {
      const id = task.id;
      if (!id) {
        rejected.push({ id: null, reason: "missing id" });
        continue;
      }

      const existing = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);

      if (!existing) {
        // New task from iOS — insert
        const title = task.title || "";
        const description = task.description || "";
        const module = task.module || "";
        const status = task.status || "待开始";
        const priority = task.priority || "中";
        const noteColor = task.note_color || task.noteColor || "paper";
        const ownerId = task.owner_id || "local_user";
        const ownerName = task.owner_name || task.owner || "我";
        const projectId = task.project_id || task.projectId || null;
        const startDate = normalizeDay(task.start_date || task.start, now.slice(0, 10));
        const dueDate = normalizeDay(task.due_date || task.end, now.slice(0, 10));
        const sortOrder = typeof task.sort_order === "number" ? task.sort_order
          : (typeof task.order === "number" ? task.order : 0);
        const deletedAt = task.deleted_at || task.deletedAt || null;

        db.prepare(`
          INSERT INTO tasks (id, title, description, module, status, priority, note_color,
            owner_id, owner_name, project_id, start_date, due_date,
            created_at, updated_at, version, last_modified_by, sync_status, sort_order, deleted_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, 'synced', ?, ?)
        `).run(id, title, description, module, status, priority, noteColor,
          ownerId, ownerName, projectId, startDate, dueDate,
          now, now, userId, sortOrder, deletedAt);

        const inserted = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
        const operation = deletedAt ? "delete" : (task._operation || "create");
        recordSyncEvent(db, "task", id, operation, userId, deviceId, inserted);
        accepted.push(toPushAccepted(inserted, deletedAt ? "deleted" : "created"));
      } else {
        const hasDeletedAt = task.deleted_at !== undefined || task.deletedAt !== undefined;
        const incomingDeletedAt = task.deleted_at !== undefined ? task.deleted_at : task.deletedAt;

        if (hasDeletedAt && incomingDeletedAt) {
          const newVersion = existing.version + 1;
          db.prepare(`
            UPDATE tasks SET
              deleted_at = ?, updated_at = ?, version = ?, last_modified_by = ?, sync_status = 'synced'
            WHERE id = ?
          `).run(incomingDeletedAt, now, newVersion, userId, id);

          const deleted = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
          recordSyncEvent(db, "task", id, "delete", userId, deviceId, deleted);
          accepted.push(toPushAccepted(deleted, "deleted"));
          continue;
        }

        // Existing non-delete updates use optimistic locking. Tombstones are handled above
        // so a stale phone can still delete without rewriting desktop-only fields.
        const clientVersion = typeof task.version === "number" ? task.version : undefined;

        if (clientVersion !== undefined && clientVersion !== existing.version) {
          rejected.push({
            id,
            reason: "version_conflict",
            clientVersion,
            serverVersion: existing.version,
          });
          continue;
        }

        const title = task.title !== undefined ? task.title : existing.title;
        const description = task.description !== undefined ? task.description : existing.description;
        const module = task.module !== undefined ? task.module : existing.module;
        const status = task.status !== undefined ? task.status : existing.status;
        const priority = task.priority !== undefined ? task.priority : existing.priority;
        const incomingNoteColor = task.note_color !== undefined ? task.note_color : task.noteColor;
        const noteColor = incomingNoteColor !== undefined && !(isIOSPush && incomingNoteColor === "paper")
          ? incomingNoteColor
          : existing.note_color;
        const ownerId = task.owner_id !== undefined ? task.owner_id : existing.owner_id;
        const ownerName = task.owner_name !== undefined ? task.owner_name
          : (task.owner !== undefined ? task.owner : existing.owner_name);
        const projectId = task.project_id !== undefined ? task.project_id
          : (task.projectId !== undefined ? task.projectId : existing.project_id);
        const incomingStartDate = task.start_date !== undefined ? task.start_date
          : (task.start !== undefined ? task.start : undefined);
        const incomingDueDate = task.due_date !== undefined ? task.due_date
          : (task.end !== undefined ? task.end : undefined);
        const startDate = normalizeDay(incomingStartDate, existing.start_date);
        const dueDate = normalizeDay(incomingDueDate, existing.due_date);
        const incomingSortOrder = typeof task.sort_order === "number" ? task.sort_order
          : (typeof task.order === "number" ? task.order : undefined);
        const sortOrder = incomingSortOrder !== undefined && !(isIOSPush && incomingSortOrder === 0)
          ? incomingSortOrder
          : existing.sort_order;
        const deletedAt = hasDeletedAt ? incomingDeletedAt : existing.deleted_at;

        const newVersion = existing.version + 1;

        db.prepare(`
          UPDATE tasks SET
            title = ?, description = ?, module = ?, status = ?, priority = ?, note_color = ?,
            owner_id = ?, owner_name = ?, project_id = ?, start_date = ?, due_date = ?,
            updated_at = ?, version = ?, last_modified_by = ?, deleted_at = ?, sort_order = ?, sync_status = 'synced'
          WHERE id = ?
        `).run(title, description, module, status, priority, noteColor,
          ownerId, ownerName, projectId, startDate, dueDate,
          now, newVersion, userId, deletedAt, sortOrder, id);

        const updated = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
        const operation = deletedAt ? "delete" : (task._operation || "update");
        recordSyncEvent(db, "task", id, operation, userId, deviceId, updated);
        accepted.push(toPushAccepted(updated, deletedAt ? "deleted" : "updated"));
      }
    } catch (err) {
      rejected.push({ id: task.id || null, reason: err.message });
    }
  }

  res.json(ok({ accepted, rejected }));
});

// ── GET /api/v1/sync/changes ─────────────────────────────
// Returns tasks changed since a given ISO timestamp.

router.get("/api/v1/sync/changes", (req, res) => {
  const db = getDatabase();
  const since = (req.query.since || "").trim();

  if (!since || isNaN(Date.parse(since))) {
    fail("INVALID_QUERY_PARAM", "since 必须是有效的 ISO 日期", 400);
  }

  const rows = db.prepare(`
    SELECT * FROM tasks WHERE updated_at >= ?
    ORDER BY updated_at ASC
  `).all(since);

  res.json(ok({
    since,
    until: new Date().toISOString(),
    tasks: rows,
  }));
});

// ── GET /api/v1/sync/status ──────────────────────────────
// Returns pending sync counts.

router.get("/api/v1/sync/status", (_req, res) => {
  const db = getDatabase();

  const totalTasks = db.prepare("SELECT COUNT(*) AS c FROM tasks WHERE deleted_at IS NULL").get().c;
  const totalSyncEvents = db.prepare("SELECT COUNT(*) AS c FROM sync_events").get().c;

  const lastEvent = db.prepare(`
    SELECT * FROM sync_events ORDER BY created_at DESC LIMIT 1
  `).get();

  res.json(ok({
    totalTasks,
    totalSyncEvents,
    lastSyncEvent: lastEvent || null,
  }));
});

module.exports = router;
