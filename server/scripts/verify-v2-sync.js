#!/usr/bin/env node

// Isolated contract check for Seqra 2.0's Space → Module → Task → Step sync path.
// It deliberately uses a temporary HOME so it cannot alter a user's LAN-server data.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const express = require("express");

const tempHome = fs.mkdtempSync(path.join(os.tmpdir(), "seqra-v2-sync-"));
process.env.HOME = tempHome;
process.env.SEQRA_DATA_DIR = path.join(tempHome, "data");

const { openDatabase } = require("../src/db");
const apiRoutes = require("../src/routes/api");
const syncRoutes = require("../src/routes/sync");
const errorHandler = require("../src/middleware/errorHandler");
const requireJSONBody = require("../src/middleware/requireJSONBody");

async function run() {
  const db = openDatabase();
  const app = express();
  app.use(express.json({ verify(req, _res, buffer) { req.rawBody = Buffer.from(buffer); } }));
  app.use(requireJSONBody);
  app.use(apiRoutes);
  app.use(syncRoutes);
  app.use(errorHandler);

  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));

  try {
    const baseURL = `http://127.0.0.1:${server.address().port}`;
    for (const [method, endpoint] of [["POST", "/api/v1/tasks"], ["PUT", "/api/v1/tasks/unknown"],
      ["PATCH", "/api/v1/daily-task-placements/reorder"], ["POST", "/api/v1/sync/push"]]) {
      for (const body of [undefined, "[]", "null", "malformed JSON"]) {
        const response = await fetch(baseURL + endpoint, { method,
          headers: { "Content-Type": "application/json" }, ...(body === undefined ? {} : { body }) });
        assert.equal(response.status, 400, `${method} ${endpoint} invalid JSON body`);
        const payload = await response.json();
        assert.equal(payload.error.code, "INVALID_JSON_BODY");
        assert.doesNotMatch(JSON.stringify(payload), /SyntaxError|Unexpected token| at /);
      }
    }
    console.log("PASS POST/PUT/PATCH missing, array, null and malformed bodies return safe 400 errors");
    const ids = {
      space: crypto.randomUUID(),
      module: crypto.randomUUID(),
      task: crypto.randomUUID(),
      step: crypto.randomUUID(),
      invalidStep: crypto.randomUUID(),
      invalidContextStep: crypto.randomUUID(),
    };

    const response = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        deviceId: "verification-device",
        tasks: [
          // Intentionally submit the child first. The server must resolve the
          // batch in parent-first order rather than reject a valid offline edit.
          {
            id: ids.step,
            title: "First Step",
            status: "待开始",
            project_id: ids.space,
            space_module_id: ids.module,
            parent_task_id: ids.task,
            step_order: 10,
            started_at: "2026-07-16T08:00:00.000Z",
            start_date: "2026-07-16",
            due_date: "2026-07-16",
            version: 1,
          },
          {
            id: ids.task,
            title: "Parent Task",
            status: "推进中",
            project_id: ids.space,
            space_module_id: ids.module,
            cycle_id: crypto.randomUUID(),
            start_date: "2026-07-16",
            due_date: "2026-07-18",
            version: 1,
          },
        ],
        spaces: [{ id: ids.space, name: "Verification Space" }],
        spaceModules: [{ id: ids.module, project_id: ids.space, name: "Verification Module", sort_order: 10 }],
      }),
    });
    assert.equal(response.status, 200);
    const push = await response.json();
    assert.equal(push.ok, true);
    assert.equal(push.data.accepted.length, 2);
    assert.equal(push.data.spaceAccepted.length, 1);
    assert.equal(push.data.moduleAccepted.length, 1);
    assert.match(db.prepare("SELECT cycle_id FROM tasks WHERE id = ?").pluck().get(ids.task), /^[0-9a-f-]{36}$/i);

    // Space and branch edits also require the last server version; omitting it
    // must not silently overwrite another device, and conflicts include the row.
    const missingVersions = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ syncProtocolVersion: 5, tasks: [],
        spaces: [{ id: ids.space, name: "Unsafe overwrite" }],
        spaceModules: [{ id: ids.module, project_id: ids.space, name: "Unsafe overwrite" }],
      }),
    });
    const missingVersionBody = await missingVersions.json();
    assert.equal(missingVersionBody.data.spaceAccepted.length, 0);
    assert.equal(missingVersionBody.data.moduleAccepted.length, 0);
    assert.equal(missingVersionBody.data.spaceRejected[0].entity.name, "Verification Space");
    assert.equal(missingVersionBody.data.moduleRejected[0].entity.name, "Verification Module");

    // Workspace edits echo only the last server-issued token. Two successive
    // renames advance 1 -> 2 -> 3; a stale client cannot overwrite either row.
    assert.equal(push.data.spaceAccepted[0].version, 1);
    assert.equal(push.data.moduleAccepted[0].version, 1);
    for (const version of [1, 2]) {
      const renamed = await fetch(`${baseURL}/api/v1/sync/push`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          syncProtocolVersion: 5,
          platform: "macos",
          deviceId: "verification-desktop",
          spaces: [{ id: ids.space, name: `Renamed Space ${version}`, version }],
          spaceModules: [{ id: ids.module, project_id: ids.space, name: `Renamed Module ${version}`, version }],
        }),
      });
      assert.equal(renamed.status, 200);
      const receipt = (await renamed.json()).data;
      assert.equal(receipt.spaceRejected.length, 0);
      assert.equal(receipt.moduleRejected.length, 0);
      assert.equal(receipt.spaceAccepted[0].version, version + 1);
      assert.equal(receipt.moduleAccepted[0].version, version + 1);
    }
    const staleWorkspace = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        spaces: [{ id: ids.space, name: "Stale Space", version: 1 }],
        spaceModules: [{ id: ids.module, project_id: ids.space, name: "Stale Module", version: 1 }],
      }),
    });
    assert.equal(staleWorkspace.status, 200);
    const staleWorkspaceReceipt = (await staleWorkspace.json()).data;
    assert.equal(staleWorkspaceReceipt.spaceRejected[0].reason, "version_conflict");
    assert.equal(staleWorkspaceReceipt.moduleRejected[0].reason, "version_conflict");
    assert.equal(staleWorkspaceReceipt.spaceRejected[0].serverVersion, 3);
    assert.equal(staleWorkspaceReceipt.moduleRejected[0].serverVersion, 3);
    assert.deepEqual(db.prepare("SELECT name, version FROM projects WHERE id = ?").get(ids.space), { name: "Renamed Space 2", version: 3 });
    assert.deepEqual(db.prepare("SELECT name, version FROM space_modules WHERE id = ?").get(ids.module), { name: "Renamed Module 2", version: 3 });
    console.log("PASS workspace rename versions 1 -> 2 -> 3; stale Space and Module edits rejected");

    // An iOS full push must preserve explicit card colours, including the
    // default `paper` colour when a user deliberately selects it.
    const coloredTaskID = crypto.randomUUID();
    const coloredTask = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        platform: "ios",
        deviceId: "verification-ios",
        tasks: [{
          id: coloredTaskID,
          title: "Colour round trip",
          note_color: "lavender",
          start_date: "2026-07-16",
          due_date: "2026-07-16",
          version: 1,
        }],
      }),
    });
    assert.equal(coloredTask.status, 200);
    assert.equal(db.prepare("SELECT note_color FROM tasks WHERE id = ?").pluck().get(coloredTaskID), "lavender");

    const resetColour = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        platform: "ios",
        deviceId: "verification-ios",
        tasks: [{ id: coloredTaskID, note_color: "paper", version: 1 }],
      }),
    });
    assert.equal(resetColour.status, 200);
    assert.equal(db.prepare("SELECT note_color FROM tasks WHERE id = ?").pluck().get(coloredTaskID), "paper");

    // This is the iOS pairing pull path: it must read the same v3 task shape
    // without taking a checkpoint/locking the database after the query.
    const taskPull = await fetch(`${baseURL}/api/v1/tasks?includeDeleted=1`);
    assert.equal(taskPull.status, 200);
    const taskPullPayload = await taskPull.json();
    assert.equal(taskPullPayload.data.length, 3);
    assert.match(taskPullPayload.data.find((task) => task.id === ids.task).cycle_id, /^[0-9a-f-]{36}$/i);

    // A completed Step is independent progress information. It must never
    // complete, delete, or otherwise rewrite its parent Task's own status.
    const completeStep = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        deviceId: "verification-device",
        tasks: [{ id: ids.step, status: "已完成", completed_at: "2026-07-16T09:30:00.000Z", version: 1 }],
      }),
    });
    assert.equal(completeStep.status, 200);
    const completeStepPayload = await completeStep.json();
    assert.equal(completeStepPayload.data.accepted.length, 1);
    assert.equal(db.prepare("SELECT status FROM tasks WHERE id = ?").get(ids.step).status, "已完成");
    assert.equal(db.prepare("SELECT started_at FROM tasks WHERE id = ?").pluck().get(ids.step), "2026-07-16T08:00:00.000Z");
    assert.equal(db.prepare("SELECT completed_at FROM tasks WHERE id = ?").pluck().get(ids.step), "2026-07-16T09:30:00.000Z");
    assert.equal(db.prepare("SELECT status FROM tasks WHERE id = ?").get(ids.task).status, "推进中");

    // A phone must send the last server version, not an incremented local
    // version. If desktop changed the row first, the stale phone edit is
    // rejected and cannot overwrite the desktop value.
    db.prepare("UPDATE tasks SET title = ?, version = version + 1 WHERE id = ?")
      .run("Desktop edit wins pending resolution", ids.task);
    const stalePhonePush = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        deviceId: "verification-ios",
        platform: "ios",
        tasks: [{ id: ids.task, title: "Stale phone edit", version: 1 }],
      }),
    });
    assert.equal(stalePhonePush.status, 200);
    const stalePhonePayload = await stalePhonePush.json();
    assert.equal(stalePhonePayload.data.accepted.length, 0);
    assert.equal(stalePhonePayload.data.rejected.length, 1);
    assert.equal(stalePhonePayload.data.rejected[0].reason, "version_conflict");
    assert.equal(stalePhonePayload.data.rejected[0].task.title, "Desktop edit wins pending resolution");
    assert.equal(db.prepare("SELECT title FROM tasks WHERE id = ?").pluck().get(ids.task), "Desktop edit wins pending resolution");

    // Tombstones and restores are existing-task mutations too: a stale phone
    // must not be able to delete a newer desktop edit without a conflict.
    const stalePhoneDelete = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        deviceId: "verification-ios",
        platform: "ios",
        tasks: [{ id: ids.task, deleted_at: new Date().toISOString(), version: 1 }],
      }),
    });
    assert.equal(stalePhoneDelete.status, 200);
    const stalePhoneDeletePayload = await stalePhoneDelete.json();
    assert.equal(stalePhoneDeletePayload.data.accepted.length, 0);
    assert.equal(stalePhoneDeletePayload.data.rejected.length, 1);
    assert.equal(stalePhoneDeletePayload.data.rejected[0].reason, "version_conflict");
    assert.equal(db.prepare("SELECT deleted_at FROM tasks WHERE id = ?").pluck().get(ids.task), null);

    // Restore is the inverse tombstone mutation and must be checked identically.
    db.prepare("UPDATE tasks SET deleted_at = ?, version = version + 1 WHERE id = ?")
      .run(new Date().toISOString(), ids.task);
    const stalePhoneRestore = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        deviceId: "verification-ios",
        platform: "ios",
        tasks: [{ id: ids.task, deleted_at: null, version: 2 }],
      }),
    });
    assert.equal(stalePhoneRestore.status, 200);
    const stalePhoneRestorePayload = await stalePhoneRestore.json();
    assert.equal(stalePhoneRestorePayload.data.accepted.length, 0);
    assert.equal(stalePhoneRestorePayload.data.rejected.length, 1);
    assert.equal(stalePhoneRestorePayload.data.rejected[0].reason, "version_conflict");
    assert.notEqual(db.prepare("SELECT deleted_at FROM tasks WHERE id = ?").pluck().get(ids.task), null);
    // The remaining relation-validation cases use this task as a live parent.
    db.prepare("UPDATE tasks SET deleted_at = NULL WHERE id = ?").run(ids.task);

    const invalid = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        tasks: [{
          id: ids.invalidStep,
          title: "Invalid nested step",
          parent_task_id: ids.step,
          start_date: "2026-07-16",
          due_date: "2026-07-16",
          version: 1,
        }],
      }),
    });
    assert.equal(invalid.status, 200);
    const invalidPush = await invalid.json();
    assert.equal(invalidPush.data.rejected.length, 1);
    assert.match(invalidPush.data.rejected[0].reason, /一层 Task Step/);

    const invalidContext = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        syncProtocolVersion: 5,
        tasks: [{
          id: ids.invalidContextStep,
          title: "Step without parent project context",
          parent_task_id: ids.task,
          start_date: "2026-07-16",
          due_date: "2026-07-16",
          version: 1,
        }],
      }),
    });
    assert.equal(invalidContext.status, 200);
    const invalidContextPush = await invalidContext.json();
    assert.equal(invalidContextPush.data.rejected.length, 1);
    assert.match(invalidContextPush.data.rejected[0].reason, /继承父任务所属 Space/);

    const changes = await fetch(`${baseURL}/api/v1/sync/changes?since=1970-01-01T00:00:00.000Z&syncProtocolVersion=5`);
    assert.equal(changes.status, 200);
    const payload = await changes.json();
    assert.equal(payload.data.tasks.length, 3);
    assert.equal(payload.data.spaces.length, 1);
    assert.equal(payload.data.spaceModules.length, 1);

    const incompatible = await fetch(`${baseURL}/api/v1/sync/push`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ syncProtocolVersion: 6, tasks: [] }),
    });
    assert.equal(incompatible.status, 426);

    // Daily Focus is intentionally independent from Task. Two devices may add
    // the same date+task relation with different local IDs; the server returns
    // the canonical ID so clients can remap their later reorder/delete intents.
    const localFocusID = crypto.randomUUID();
    const concurrentFocusID = crypto.randomUUID();
    const focusDate = "2026-07-16";
    const firstFocus = await fetch(`${baseURL}/api/v1/daily-task-placements`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ id: localFocusID, date: focusDate, task_id: ids.task }),
    });
    assert.equal(firstFocus.status, 201);
    const firstFocusPayload = await firstFocus.json();
    assert.equal(firstFocusPayload.data.id, localFocusID);

    const duplicateFocus = await fetch(`${baseURL}/api/v1/daily-task-placements`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ id: concurrentFocusID, date: focusDate, task_id: ids.task }),
    });
    assert.equal(duplicateFocus.status, 200);
    const duplicateFocusPayload = await duplicateFocus.json();
    assert.equal(duplicateFocusPayload.data.id, localFocusID);

    const reordered = await fetch(`${baseURL}/api/v1/daily-task-placements/reorder`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ date: focusDate, items: [{ id: localFocusID, sort_order: 10 }] }),
    });
    assert.equal(reordered.status, 200);

    const focusList = await fetch(`${baseURL}/api/v1/daily-task-placements`);
    const focusListPayload = await focusList.json();
    assert.equal(focusListPayload.data.length, 1);
    assert.equal(focusListPayload.data[0].id, localFocusID);

    // macOS task-folder links are intentionally device-local. The shared
    // server schema and emitted task payloads must never contain a filesystem
    // path, bookmark or folder-link record that another device could receive.
    const sharedFolderTables = db.prepare(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'task_folder_links'"
    ).all();
    assert.equal(sharedFolderTables.length, 0);
    const latestTaskPayload = db.prepare(
      "SELECT payload_json FROM sync_events WHERE entity_type = 'task' ORDER BY created_at DESC LIMIT 1"
    ).pluck().get();
    assert.equal(/folder|bookmark|file:\/\//i.test(latestTaskPayload), false);

    // query_only proves both GET paths perform no hidden UPDATE, even if a
    // future fixture has no rows requiring repair. Read results stay unchanged.
    const beforeRead = db.prepare("SELECT id, project_id, space_module_id, updated_at, version FROM tasks ORDER BY id").all();
    db.pragma("query_only = ON");
    try {
      assert.equal((await fetch(`${baseURL}/api/v1/tasks?includeDeleted=1`)).status, 200);
      assert.equal((await fetch(`${baseURL}/api/v1/sync/changes?since=1970-01-01T00:00:00.000Z&syncProtocolVersion=5`)).status, 200);
    } finally { db.pragma("query_only = OFF"); }
    assert.deepEqual(db.prepare("SELECT id, project_id, space_module_id, updated_at, version FROM tasks ORDER BY id").all(), beforeRead);
    console.log("PASS task and sync GETs succeed with SQLite query_only and preserve timestamps/versions");

    // Force an actual SQLite failure in both the ordinary API and the sync
    // per-item rejection path. Details must stay in internal logs only.
    db.exec("CREATE TRIGGER verification_private_error BEFORE UPDATE OF title ON tasks BEGIN SELECT RAISE(ABORT, 'private SQLite diagnostic verification_secret'); END;");
    try {
      const ordinaryFailure = await fetch(`${baseURL}/api/v1/tasks/${ids.task}`, { method: "PUT",
        headers: { "Content-Type": "application/json" }, body: JSON.stringify({ title: "must fail safely" }) });
      assert.equal(ordinaryFailure.status, 500);
      const ordinaryError = await ordinaryFailure.json();
      assert.equal(ordinaryError.error.code, "INTERNAL_ERROR");
      assert.doesNotMatch(JSON.stringify(ordinaryError), /SQLite|SQLITE|verification_secret|constraint| at /);
      const version = db.prepare("SELECT version FROM tasks WHERE id = ?").pluck().get(ids.task);
      const syncFailure = await fetch(`${baseURL}/api/v1/sync/push`, { method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ syncProtocolVersion: 5, tasks: [{ id: ids.task, title: "must fail safely", version }] }) });
      assert.equal(syncFailure.status, 200);
      const rejection = (await syncFailure.json()).data.rejected[0];
      assert.ok(rejection);
      assert.doesNotMatch(JSON.stringify(rejection), /SQLite|SQLITE|verification_secret|constraint| at /);
      assert.match(rejection.reason, /服务器日志/);
    } finally { db.exec("DROP TRIGGER verification_private_error"); }
    console.log("PASS actual SQLite failures are redacted in API errors and sync item rejections");

    // iOS deliberately signs DELETE with an empty payload.
    const removedFocus = await fetch(`${baseURL}/api/v1/daily-task-placements/${localFocusID}`, { method: "DELETE" });
    assert.equal(removedFocus.status, 200);
    assert.notEqual((await removedFocus.json()).data.deleted_at, null);
    console.log("PASS empty-body iOS-style DELETE remains compatible with protocol v5");
    console.log("Seqra v2 sync verification passed.");
  } finally {
    await new Promise((resolve) => server.close(resolve));
    db.close();
    fs.rmSync(tempHome, { recursive: true, force: true });
  }
}

run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
