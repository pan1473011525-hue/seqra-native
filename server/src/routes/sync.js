const { Router } = require("express");
const crypto = require("node:crypto");
const { getDatabase } = require("../db");
const { clientError } = require("../middleware/errorHandler");
const { MIN_SYNC_PROTOCOL_VERSION, MAX_SYNC_PROTOCOL_VERSION } = require("../config");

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

function toEntityAccepted(entityType, row, status) {
  return { id: row.id, entityType, status, version: row.version, entity: row };
}

function upsertSpace(db, space, { userId, deviceId, now }) {
  if (!space?.id) return { rejected: { id: null, reason: "space missing id" } };
  const existing = db.prepare("SELECT * FROM projects WHERE id = ?").get(space.id);
  const clientVersion = typeof space.version === "number" ? space.version : undefined;
  if (existing && (clientVersion === undefined || clientVersion !== existing.version)) {
    return { rejected: { id: space.id, reason: "version_conflict", clientVersion, serverVersion: existing.version, entity: existing } };
  }
  const name = space.name !== undefined ? String(space.name).trim() : existing?.name;
  if (!name) return { rejected: { id: space.id, reason: "space name required" } };
  const description = space.description !== undefined ? String(space.description || "") : (existing?.description || "");
  const icon = space.icon !== undefined ? String(space.icon || "folder") : (existing?.icon || "folder");
  const deletedAt = space.deleted_at !== undefined ? space.deleted_at : (space.deletedAt !== undefined ? space.deletedAt : existing?.deleted_at || null);
  if (!existing) {
    db.prepare(`INSERT INTO projects (id,name,description,icon,status,created_by,created_at,updated_at,deleted_at,version,last_modified_by,sync_status)
      VALUES (?,?,?,?,?,?,?,?,?,1,?,'synced')`).run(space.id, name, description, icon, "active", userId, now, now, deletedAt, userId);
  } else {
    db.prepare(`UPDATE projects SET name=?, description=?, icon=?, updated_at=?, deleted_at=?, version=?, last_modified_by=?, sync_status='synced' WHERE id=?`)
      .run(name, description, icon, now, deletedAt, existing.version + 1, userId, space.id);
  }
  const row = db.prepare("SELECT * FROM projects WHERE id = ?").get(space.id);
  recordSyncEvent(db, "space", row.id, row.deleted_at ? "delete" : (existing ? "update" : "create"), userId, deviceId, row);
  return { accepted: toEntityAccepted("space", row, row.deleted_at ? "deleted" : (existing ? "updated" : "created")) };
}

function upsertSpaceModule(db, module, { userId, deviceId, now }) {
  if (!module?.id || !(module.project_id || module.projectId || module.spaceID || module.space_id || module.spaceId)) return { rejected: { id: module?.id || null, reason: "space module requires id and project" } };
  const projectId = module.project_id || module.projectId || module.space_id || module.spaceID || module.spaceId;
  const space = db.prepare("SELECT id FROM projects WHERE id = ? AND deleted_at IS NULL").get(projectId);
  if (!space) return { rejected: { id: module.id, reason: "SPACE_NOT_FOUND" } };
  const existing = db.prepare("SELECT * FROM space_modules WHERE id = ?").get(module.id);
  const clientVersion = typeof module.version === "number" ? module.version : undefined;
  if (existing && (clientVersion === undefined || clientVersion !== existing.version)) return { rejected: { id: module.id, reason: "version_conflict", clientVersion, serverVersion: existing.version, entity: existing } };
  const name = module.name !== undefined ? String(module.name).trim() : existing?.name;
  if (!name) return { rejected: { id: module.id, reason: "space module name required" } };
  const sortOrder = typeof module.sort_order === "number" ? module.sort_order : (typeof module.sortOrder === "number" ? module.sortOrder : existing?.sort_order || 0);
  const deletedAt = module.deleted_at !== undefined ? module.deleted_at : (module.deletedAt !== undefined ? module.deletedAt : existing?.deleted_at || null);
  if (!existing) db.prepare(`INSERT INTO space_modules (id,project_id,name,sort_order,created_at,updated_at,deleted_at,version,last_modified_by,sync_status)
    VALUES (?,?,?,?,?,?,?,1,?,'synced')`).run(module.id, projectId, name, sortOrder, now, now, deletedAt, userId);
  else db.prepare(`UPDATE space_modules SET project_id=?,name=?,sort_order=?,updated_at=?,deleted_at=?,version=?,last_modified_by=?,sync_status='synced' WHERE id=?`)
    .run(projectId, name, sortOrder, now, deletedAt, existing.version + 1, userId, module.id);
  const row = db.prepare("SELECT * FROM space_modules WHERE id = ?").get(module.id);
  recordSyncEvent(db, "space_module", row.id, row.deleted_at ? "delete" : (existing ? "update" : "create"), userId, deviceId, row);
  return { accepted: toEntityAccepted("space_module", row, row.deleted_at ? "deleted" : (existing ? "updated" : "created")) };
}

function repairTaskProjectsFromModules(db, now) {
  db.prepare(`
    UPDATE tasks
    SET project_id = (
      SELECT project_id
      FROM space_modules
      WHERE space_modules.id = tasks.space_module_id
        AND space_modules.deleted_at IS NULL
    ),
    updated_at = ?
    WHERE space_module_id IS NOT NULL
      AND EXISTS (
        SELECT 1
        FROM space_modules
        WHERE space_modules.id = tasks.space_module_id
          AND space_modules.deleted_at IS NULL
          AND COALESCE(tasks.project_id, '') != space_modules.project_id
      )
  `).run(now);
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

function requireProtocolVersion(req) {
  const value = Number(req.body?.syncProtocolVersion ?? req.query?.syncProtocolVersion ?? 0);
  if (!Number.isInteger(value) || value < MIN_SYNC_PROTOCOL_VERSION || value > MAX_SYNC_PROTOCOL_VERSION) {
    fail(
      "SYNC_PROTOCOL_UPGRADE_REQUIRED",
      `Seqra 2.4 supports sync protocol v${MIN_SYNC_PROTOCOL_VERSION} through v${MAX_SYNC_PROTOCOL_VERSION}.`,
      426
    );
  }
}

function validateTaskRelations(db, { projectId, spaceModuleId, parentTaskId, taskId }) {
  if (spaceModuleId) {
    const module = db.prepare(
      "SELECT project_id FROM space_modules WHERE id = ? AND deleted_at IS NULL"
    ).get(spaceModuleId);
    if (!module) fail("SPACE_MODULE_NOT_FOUND", "Space Module 不存在或已删除", 422);
    if (!projectId || module.project_id !== projectId) {
      fail("SPACE_MODULE_MISMATCH", "Space Module 必须属于任务所属 Space", 422);
    }
  }

  if (parentTaskId) {
    if (parentTaskId === taskId) fail("TASK_STEP_SELF_REFERENCE", "Task Step 不能指向自身", 422);
    const parent = db.prepare(
      "SELECT parent_task_id, project_id, space_module_id FROM tasks WHERE id = ? AND deleted_at IS NULL"
    ).get(parentTaskId);
    if (!parent) fail("TASK_STEP_PARENT_NOT_FOUND", "父任务不存在或已删除", 422);
    if (parent.parent_task_id) {
      fail("TASK_STEP_DEPTH_EXCEEDED", "Seqra 2.0 仅支持一层 Task Step", 422);
    }
    // A Step is part of its parent Task's execution, rather than an independently
    // classified task. Keep its project context exactly aligned with its parent so
    // Space can render one coherent Space → Module → Task → Step hierarchy.
    if ((parent.project_id || null) !== (projectId || null)) {
      fail("TASK_STEP_SPACE_MISMATCH", "Task Step 必须继承父任务所属 Space 或暂不归类状态", 422);
    }
    if ((parent.space_module_id || null) !== (spaceModuleId || null)) {
      fail("TASK_STEP_SPACE_MODULE_MISMATCH", "Task Step 必须继承父任务所属 Space Module", 422);
    }
  }
}

// ── POST /api/v1/sync/push ───────────────────────────────
// iOS pushes local changes to server. Each task carries its version for conflict detection.

router.post("/api/v1/sync/push", (req, res) => {
  requireProtocolVersion(req);
  const db = getDatabase();
  const now = new Date().toISOString();
  const tasks = Array.isArray(req.body.tasks) ? req.body.tasks : [];
  const spaces = Array.isArray(req.body.spaces) ? req.body.spaces
    : (Array.isArray(req.body.projects) ? req.body.projects : []);
  const spaceModules = Array.isArray(req.body.spaceModules) ? req.body.spaceModules
    : (Array.isArray(req.body.space_modules) ? req.body.space_modules
      : (Array.isArray(req.body.modules) ? req.body.modules : []));
  const deviceId = (req.body.deviceId || "").trim() || null;
  const userId = (req.body.userId || "").trim() || "local_user";
  const platform = (req.body.platform || "").trim().toLowerCase();
  const isIOSPush = platform === "ios" || (!!deviceId && deviceId !== "desktop");

  const accepted = [];
  const rejected = [];

  const spaceAccepted = [];
  const spaceRejected = [];
  const moduleAccepted = [];
  const moduleRejected = [];
  for (const space of spaces) {
    const result = upsertSpace(db, space, { userId, deviceId, now });
    if (result.accepted) spaceAccepted.push(result.accepted); else spaceRejected.push(result.rejected);
  }
  for (const module of spaceModules) {
    const result = upsertSpaceModule(db, module, { userId, deviceId, now });
    if (result.accepted) moduleAccepted.push(result.accepted); else moduleRejected.push(result.rejected);
  }
  repairTaskProjectsFromModules(db, now);

  // A device may create a parent Task and one or more Task Steps while offline.
  // Accept that single batch even if the local queue happens to emit a Step before
  // its parent: v2 only permits one level, so a parent-first ordering is sufficient.
  const orderedTasks = [...tasks].sort((lhs, rhs) => {
    const lhsParentID = lhs.parent_task_id || lhs.parentTaskId || null;
    const rhsParentID = rhs.parent_task_id || rhs.parentTaskId || null;
    if (lhsParentID === rhs.id) return 1;
    if (rhsParentID === lhs.id) return -1;
    return 0;
  });

  for (const task of orderedTasks) {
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
        const status = task.status || "待开始";
        const priority = task.priority || "中";
        const noteColor = task.note_color || task.noteColor || "paper";
        const ownerId = task.owner_id || "local_user";
        const ownerName = task.owner_name || task.owner || "我";
        let projectId = task.project_id || task.projectId || task.space_id || task.spaceId || null;
        const spaceModuleId = task.space_module_id || task.spaceModuleId || null;
        if (!projectId && spaceModuleId) {
          const module = db.prepare("SELECT project_id FROM space_modules WHERE id = ? AND deleted_at IS NULL").get(spaceModuleId);
          projectId = module?.project_id || null;
        }
        const cycleId = task.cycle_id || task.cycleId || null;
        const parentTaskId = task.parent_task_id || task.parentTaskId || null;
        const stepOrder = typeof task.step_order === "number" ? task.step_order
          : (typeof task.stepOrder === "number" ? task.stepOrder : 0);
        const startDate = normalizeDay(task.start_date || task.start, now.slice(0, 10));
        const dueDate = normalizeDay(task.due_date || task.end, now.slice(0, 10));
        const sortOrder = typeof task.sort_order === "number" ? task.sort_order
          : (typeof task.order === "number" ? task.order : 0);
        const deletedAt = task.deleted_at || task.deletedAt || null;
        const startedAt = task.started_at !== undefined ? task.started_at : (task.startedAt ?? null);
        const completedAt = task.completed_at !== undefined ? task.completed_at : (task.completedAt ?? null);

        validateTaskRelations(db, { projectId, spaceModuleId, parentTaskId, taskId: id });

        db.prepare(`
          INSERT INTO tasks (id, title, description, status, priority, note_color,
            owner_id, owner_name, project_id, space_module_id, cycle_id, parent_task_id, step_order, start_date, due_date,
            created_at, updated_at, version, last_modified_by, sync_status, sort_order, deleted_at, started_at, completed_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ?, ?, ?, ?)
        `).run(id, title, description, status, priority, noteColor,
          ownerId, ownerName, projectId, spaceModuleId, cycleId, parentTaskId, stepOrder, startDate, dueDate,
          now, now, typeof task.version === "number" ? task.version : 1, userId, sortOrder, deletedAt, startedAt, completedAt);

        const inserted = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
        const operation = deletedAt ? "delete" : (task._operation || "create");
        recordSyncEvent(db, "task", id, operation, userId, deviceId, inserted);
        accepted.push(toPushAccepted(inserted, deletedAt ? "deleted" : "created"));
      } else {
        const hasDeletedAt = task.deleted_at !== undefined || task.deletedAt !== undefined;
        const incomingDeletedAt = task.deleted_at !== undefined ? task.deleted_at : task.deletedAt;

        // Every mutation of an existing task (including delete and restore) must
        // carry the last server version. A stale tombstone used to bypass this
        // check, silently winning over a newer desktop edit.
        const clientVersion = typeof task.version === "number" ? task.version : undefined;

        if (clientVersion === undefined || clientVersion !== existing.version) {
          rejected.push({
            id,
            reason: "version_conflict",
            clientVersion,
            serverVersion: existing.version,
            task: existing,
          });
          continue;
        }

        const title = task.title !== undefined ? task.title : existing.title;
        const description = task.description !== undefined ? task.description : existing.description;
        const status = task.status !== undefined ? task.status : existing.status;
        const priority = task.priority !== undefined ? task.priority : existing.priority;
        const incomingNoteColor = task.note_color !== undefined ? task.note_color : task.noteColor;
        // Older iOS clients omitted this field entirely, so retain the server
        // value only when it is absent. Current clients always send it, and
        // `paper` is a valid user-selected colour rather than a sentinel.
        const noteColor = incomingNoteColor !== undefined
          ? incomingNoteColor
          : existing.note_color;
        const ownerId = task.owner_id !== undefined ? task.owner_id : existing.owner_id;
        const ownerName = task.owner_name !== undefined ? task.owner_name
          : (task.owner !== undefined ? task.owner : existing.owner_name);
        let projectId = task.project_id !== undefined ? task.project_id
          : (task.projectId !== undefined ? task.projectId
            : (task.space_id !== undefined ? task.space_id
              : (task.spaceId !== undefined ? task.spaceId : existing.project_id)));
        const spaceModuleId = task.space_module_id !== undefined ? task.space_module_id
          : (task.spaceModuleId !== undefined ? task.spaceModuleId : existing.space_module_id);
        if (!projectId && spaceModuleId) {
          const module = db.prepare("SELECT project_id FROM space_modules WHERE id = ? AND deleted_at IS NULL").get(spaceModuleId);
          projectId = module?.project_id || null;
        }
        const cycleId = task.cycle_id !== undefined ? task.cycle_id
          : (task.cycleId !== undefined ? task.cycleId : existing.cycle_id);
        const parentTaskId = task.parent_task_id !== undefined ? task.parent_task_id
          : (task.parentTaskId !== undefined ? task.parentTaskId : existing.parent_task_id);
        const incomingStepOrder = typeof task.step_order === "number" ? task.step_order
          : (typeof task.stepOrder === "number" ? task.stepOrder : undefined);
        const stepOrder = incomingStepOrder ?? existing.step_order;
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
        const startedAt = task.started_at !== undefined
          ? task.started_at
          : (task.startedAt !== undefined ? task.startedAt : existing.started_at);
        const completedAt = task.completed_at !== undefined
          ? task.completed_at
          : (task.completedAt !== undefined ? task.completedAt : existing.completed_at);

        const newVersion = existing.version + 1;
        validateTaskRelations(db, { projectId, spaceModuleId, parentTaskId, taskId: id });

        db.prepare(`
          UPDATE tasks SET
            title = ?, description = ?, status = ?, priority = ?, note_color = ?,
            owner_id = ?, owner_name = ?, project_id = ?, space_module_id = ?, cycle_id = ?, parent_task_id = ?, step_order = ?, start_date = ?, due_date = ?,
            updated_at = ?, version = ?, last_modified_by = ?, deleted_at = ?, sort_order = ?, started_at = ?, completed_at = ?, sync_status = 'synced'
          WHERE id = ?
        `).run(title, description, status, priority, noteColor,
          ownerId, ownerName, projectId, spaceModuleId, cycleId, parentTaskId, stepOrder, startDate, dueDate,
          now, newVersion, userId, deletedAt, sortOrder, startedAt, completedAt, id);

        const updated = db.prepare("SELECT * FROM tasks WHERE id = ?").get(id);
        const operation = deletedAt ? "delete" : (task._operation || "update");
        recordSyncEvent(db, "task", id, operation, userId, deviceId, updated);
        accepted.push(toPushAccepted(updated, deletedAt ? "deleted" : "updated"));
      }
    } catch (err) {
      console.error("[sync task rejected]", err.stack || err.message || err);
      rejected.push({ id: task.id || null, reason: clientError(err).message });
    }
  }

  res.json(ok({ accepted, rejected, spaceAccepted, spaceRejected, moduleAccepted, moduleRejected }));
});

// ── GET /api/v1/sync/changes ─────────────────────────────
// Returns tasks changed since a given ISO timestamp.

router.get("/api/v1/sync/changes", (req, res) => {
  requireProtocolVersion(req);
  const db = getDatabase();
  const since = (req.query.since || "").trim();

  if (!since || isNaN(Date.parse(since))) {
    fail("INVALID_QUERY_PARAM", "since 必须是有效的 ISO 日期", 400);
  }

  const rows = db.prepare(`
    SELECT * FROM tasks WHERE updated_at >= ?
    ORDER BY updated_at ASC
  `).all(since);

  const spaces = db.prepare("SELECT * FROM projects WHERE updated_at >= ? ORDER BY updated_at ASC").all(since);
  const spaceModules = db.prepare("SELECT * FROM space_modules WHERE updated_at >= ? ORDER BY updated_at ASC").all(since);

  res.json(ok({
    since,
    until: new Date().toISOString(),
    tasks: rows,
    spaces,
    spaceModules,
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
