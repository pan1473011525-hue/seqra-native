# Android Feature Alignment Plan

> Updated: 2026-07-11
> Scope: Android Phase 1 development baseline
> Sources: `docs/android-architecture-audit.md`, `docs/cross-platform-development-pitfalls.md`, current Mac/iOS/Windows sync behavior

---

## 1. Goal

Android Phase 1 should bring the native Kotlin + Compose client to a usable Mac/iOS-compatible mobile baseline without changing Server, Windows, macOS schema, or the LAN sync protocol.

The target chain is:

```text
Mac/iOS standard
  -> Windows adaptation lessons
  -> cross-platform constraints
  -> Android Phase 1 implementation
```

Android must not become a separate product dialect. It should use the existing Server API and the same task/module/daily placement semantics as Mac and iOS.

---

## 2. Android vs iOS Feature Gaps

### 2.1 Board

Android already has the board shell, task cards, range chips, and basic task detail navigation. The main gaps are:

- Range chips are partly decorative; Android must actually filter by week/month/quarter/all.
- Date subtitle must be computed from the selected range, not hardcoded.
- Search and sort buttons must become real controls.
- Completion filtering must match the product intent: unfinished by default, with access to completed tasks.
- Add task must open a real editor instead of creating a fixed draft.
- Card delete/edit affordances are missing.

### 2.2 Todo

Android has a Todo screen with filters and deadline groups. The gaps are:

- Add overdue grouping and visual warning.
- Align status filters with iOS/Mac semantics.
- Add task creation entry.
- Add delete/restore lifecycle through `deletedAt` tombstones.

### 2.3 Task Detail and Editing

Android detail can show task fields and edit status/note. Phase 1 must add:

- Full task editor for title, module, owner, start date, due date, priority, status, note color, and note.
- Date picker fields using local `yyyy-MM-dd`, never UTC slicing.
- Priority/status selectors using existing enum values.
- Save flow that marks pending create/update/delete consistently.

### 2.4 Settings and Utility Pages

Android settings already covers pairing, health check, pull, push, and basic status. Phase 1 must turn dead entries into real flows where they are part of the minimum product baseline:

- Recycle bin list.
- Restore from recycle bin.
- Conflict page can remain minimal, but must not claim unsupported conflict resolution.
- Feedback messages should be one-shot events, not replayed when switching tabs.

### 2.5 Daily Board

iOS now has a Daily Board backed by `daily_task_placements`. Android currently does not. This is not Phase 1 unless specifically pulled forward.

Daily Board includes:

- Today's task page.
- Date navigation.
- Add to today.
- Remove from today.
- Placement reorder.
- Task summary.

These are Phase 2 because they require a dedicated placement model and mutation lifecycle.

---

## 3. Phase 1 Scope

Phase 1 is the Android usable-workflow baseline.

### 3.1 Must Build

1. Board filtering and sorting
   - Implement week/month/quarter/all filtering.
   - Compute display date ranges.
   - Add search by title, module, owner, and note.
   - Add sort by due date, priority, and status.

2. Full task editor
   - New task flow.
   - Edit existing task flow.
   - Use existing `SeqraTask` fields only.
   - Mark `PENDING_CREATE` or `PENDING_UPDATE` correctly.

3. Delete and recycle bin
   - Soft delete with `deletedAt`.
   - Mark `PENDING_DELETE`.
   - Hide deleted tasks from active board/todo lists.
   - Show deleted tasks in recycle bin.
   - Restore by clearing `deletedAt` and marking pending update.

4. Sync lifecycle hardening
   - Push only local pending work.
   - Accepted push must write back server version and synced status.
   - Rejected version conflict must become conflict or failed, not silently synced.
   - Pull failure must preserve local cache/current list.

5. Mobile cache source isolation
   - Bind pulled/cached task snapshots to `serverURL` or an equivalent sync source namespace.
   - Switching paired server must never reuse another server's pulled visible cache.
   - Local `deletedAt` and pending delete tombstones must override pulled visible cache.

6. Settings flow cleanup
   - Make settings rows honest: no dead links that imply a feature exists.
   - Use one-shot UI events for snackbar/feedback.
   - Keep pairing as LAN server URL plus health check.

### 3.2 May Build if Low Risk

- Basic conflict list using already available server snapshots.
- Module list parsing from Server response.
- Manual reconnect/test connection polish.
- Lightweight local logging around pull/push failures.

### 3.3 Must Not Build in Phase 1

- Room migration.
- Hilt or dependency injection rewrite.
- Retrofit/Ktor rewrite.
- Full ViewModel split.
- Daily Board placement system.
- Task summary.
- Notifications.
- QR scanning as the default pairing flow unless explicitly requested.
- Any Server API or schema change.

---

## 4. Phase 2 Deferred Scope

Phase 2 is for deeper parity and architecture evolution after Phase 1 workflows are stable.

### 4.1 Product Features

- Daily Board with `daily_task_placements`.
- Add/remove/reorder today's tasks.
- Pending Daily placement mutations.
- Task summary page.
- Notification settings and deadline reminders.
- Rich conflict resolution page.
- QR scan pairing or automatic discovery.

### 4.2 Architecture

- Migrate task storage from DataStore JSON snapshot to Room.
- Add typed JSON serialization, such as kotlinx.serialization or Moshi.
- Evaluate Retrofit/Ktor only after API behavior is stable.
- Split ViewModel by domain if `SeqraViewModel` becomes too large.
- Add DI only when testability or construction complexity requires it.

---

## 5. Sync Boundary

Android must follow the shared LAN sync boundary.

### 5.1 Enters Server/LAN Sync

- Task.
- Module metadata.
- Daily placement, when Phase 2 implements it.

### 5.2 Stays Local

- Canvas.
- Canvas assets.
- UI theme.
- Window or device layout state.
- Local preferences.
- Local logs.
- Backup files.

### 5.3 Explicitly Forbidden

- Canvas sync.
- Image/material asset sync.
- Android-specific sync endpoint.
- Android-specific payload shape.
- Android-only task model fields.
- Changing Server behavior for Android convenience.

---

## 6. Data Model Requirements

Mac schema is the source of truth. Android models must remain compatible with Mac, iOS, Windows, and Server.

### 6.1 Task

Android task fields must continue to map to the shared task model:

- `id`
- `title`
- `description` / `note`
- `module`
- `status`
- `priority`
- `note_color`
- `owner_name`
- `start_date`
- `due_date`
- `created_at`
- `updated_at`
- `deleted_at`
- `sort_order`
- `version`
- `last_modified_by`
- `sync_status`

### 6.2 Dates

Planner dates must be local day strings:

```text
yyyy-MM-dd
```

Do not use UTC conversion such as `toISOString().slice(0, 10)` for planner dates.

### 6.3 Sync Status

Use the existing lifecycle only:

- `synced`
- `pending_create`
- `pending_update`
- `pending_delete`
- `syncing`
- `failed`
- `conflict`

Do not introduce Android-only status values.

### 6.4 Deleted Tasks

Soft delete is a tombstone:

- Set `deletedAt`.
- Mark `pending_delete`.
- Keep enough task fields to push the tombstone.
- Active lists must filter deleted IDs from local state, pending delete queue/state, and pulled cache.

### 6.5 Mobile Cache Namespace

All pulled task snapshots must be bound to the sync source.

Allowed namespace keys:

- `serverURL`
- stable server id, if one is later exposed by the existing protocol
- equivalent pairing/session source id

Forbidden:

- global `pulledTasks`
- global `cachedTasks`
- global `visibleTasks`
- any cache that survives server switching without namespace separation

This rule exists because iOS previously reproduced deleted tasks when a phone pulled from Mac, switched to Windows, and reused old `pulledVisibleTasks`.

---

## 7. Development Order

Phase 1 should proceed in small, testable commits.

### Step 1: Read and Lock Constraints

Read first:

- `docs/cross-platform-development-pitfalls.md`
- `docs/android-architecture-audit.md`
- `docs/android-feature-alignment-plan.md`
- `docs/android-lan-sync-test.md`

Confirm no Server, Windows, Swift, or SQLite schema changes are needed.

### Step 2: Cache and Delete Safety

Before adding new UI, make Android's active task source safe:

- Cache is namespaced by sync source.
- Active tasks exclude local deleted tasks.
- Active tasks exclude pending deletes.
- Pull failure preserves current state.
- Switching `serverURL` does not reuse old pulled visible snapshots.

### Step 3: Board and Todo Real Behavior

Implement filters, search, sort, and overdue grouping.

This should be mostly ViewModel/state logic plus UI controls already present in the shell.

### Step 4: Navigation Baseline

Introduce Navigation Compose only if needed to support task editor/recycle bin/settings subpages cleanly.

Avoid broad screen rewrites.

### Step 5: Full Task Editor

Add new/edit flows and ensure saved changes become pending local work.

Verification must include:

- Create task.
- Edit all fields.
- Restart app and preserve local pending state.
- Push accepted result and verify version/sync status.

### Step 6: Delete and Recycle Bin

Add soft delete, recycle bin listing, and restore.

Verification must include:

- Delete task.
- Task disappears from board/todo.
- Task appears in recycle bin.
- Restart app and task stays deleted.
- Push tombstone.
- Accepted delete remains hidden.

### Step 7: Sync Polish

Fix accepted/rejected push handling, feedback events, and minimal conflict visibility.

Do not implement multi-device reconciliation in Phase 1.

### Step 8: Real Device LAN Validation

Use `docs/android-lan-sync-test.md`.

Minimum validation:

- Save Mac LAN server URL.
- Health check.
- Pull tasks.
- Edit task.
- Push task.
- Confirm Mac receives update.
- Delete task and confirm it does not resurrect after app restart.

---

## 8. Phase 1 Acceptance Criteria

Android Phase 1 is complete when:

- Board range filtering, search, and sort work.
- Todo grouping includes overdue behavior.
- Full task creation and editing work.
- Soft delete and recycle bin work.
- Pull/push still use existing Server API.
- Cached task snapshots are bound to sync source.
- Deleted tasks do not resurrect from cache.
- No Android-only task fields, sync states, or endpoints were introduced.
- No Server, Windows, Swift, or SQLite schema changes were required.
- Real-device LAN validation is recorded.

---

## 9. Non-goals

- Cloud sync.
- Account system.
- Web client.
- Canvas sync.
- Multi-server reconciliation.
- Cross-device automatic merge beyond existing optimistic-lock behavior.
- APK packaging or release work unless explicitly requested.
