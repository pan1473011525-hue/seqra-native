use rusqlite::{Connection, OpenFlags, OptionalExtension};
use std::collections::HashSet;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

pub struct Database {
    pub conn: Mutex<Connection>,
}

impl Database {
    pub fn open() -> Result<Self, String> {
        let path = db_path()?;
        // Ensure parent directory exists
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("Failed to create data dir: {}", e))?;
        }

        // Legacy migration: copy old DB if new one doesn't exist
        Self::migrate_legacy_if_needed(&path);

        let conn = Connection::open(&path)
            .map_err(|e| format!("Failed to open SQLite: {}", e))?;

        conn.execute_batch("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;")
            .map_err(|e| format!("Failed to set pragmas: {}", e))?;

        let db = Database {
            conn: Mutex::new(conn),
        };
        db.create_schema()?;
        db.seed_defaults()?;
        Ok(db)
    }

    fn create_schema(&self) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        Self::migrate_task_canvas_to_mac_schema(&conn)?;
        conn.execute_batch(super::schema::SCHEMA_SQL)
            .map_err(|e| format!("Schema init failed: {}", e))?;
        Ok(())
    }

    fn migrate_task_canvas_to_mac_schema(conn: &Connection) -> Result<(), String> {
        let table_exists: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'task_canvas_items'",
                [],
                |row| row.get(0),
            )
            .map_err(|e| format!("Check canvas table: {}", e))?;
        if table_exists == 0 {
            return Ok(());
        }

        let columns: Vec<String> = conn
            .prepare("PRAGMA table_info(task_canvas_items)")
            .map_err(|e| format!("Prepare canvas schema check: {}", e))?
            .query_map([], |row| row.get::<_, String>(1))
            .map_err(|e| format!("Read canvas schema: {}", e))?
            .filter_map(Result::ok)
            .collect();

        let has_mac_fields = columns.iter().any(|name| name == "item_type")
            && columns.iter().any(|name| name == "text_content")
            && columns.iter().any(|name| name == "image_path");
        let has_legacy_owner = columns.iter().any(|name| name == "owner_task_id");
        if has_mac_fields && !has_legacy_owner {
            return Ok(());
        }

        conn.execute_batch(
            "
            BEGIN IMMEDIATE;
            CREATE TABLE IF NOT EXISTS task_canvas_items_legacy_task_cards AS
                SELECT * FROM task_canvas_items;
            DROP TABLE task_canvas_items;
            COMMIT;
            ",
        )
        .map_err(|e| format!("Migrate legacy task-card canvas: {}", e))?;
        Ok(())
    }

    fn seed_defaults(&self) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;

        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();

        // Ensure default user exists
        conn.execute(
            "INSERT OR IGNORE INTO users (id, display_name, created_at, updated_at)
             VALUES ('local_user', '我', ?1, ?1)",
            rusqlite::params![now],
        )
        .map_err(|e| format!("Seed user failed: {}", e))?;

        let defaults: [(&str, f64); 5] = [
            ("内容生产", 10.0),
            ("客户交付", 20.0),
            ("运营管理", 30.0),
            ("效率工具", 40.0),
            ("其他", 50.0),
        ];

        for (name, order) in defaults {
            let module_id = uuid::Uuid::new_v4().to_string();
            conn.execute(
                "INSERT OR IGNORE INTO modules (id, name, sort_order, created_at, updated_at)
                 VALUES (?1, ?2, ?3, ?4, ?4)",
                rusqlite::params![module_id, name, order, now],
            )
            .map_err(|e| format!("Seed module '{}' failed: {}", name, e))?;
        }

        Ok(())
    }

    fn migrate_legacy_if_needed(new_path: &PathBuf) {
        if new_path.exists() {
            return;
        }
        let legacy = legacy_db_path();
        if legacy.exists() {
            let _ = std::fs::copy(&legacy, new_path);
        }
    }

    pub fn load_tasks(&self) -> Result<Vec<TaskRow>, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let mut stmt = conn
            .prepare(
                "SELECT id, title, description, module, status, priority, note_color,
                        owner_name, start_date, due_date, sort_order, deleted_at,
                        created_at, updated_at, version, last_modified_by, sync_status
                 FROM tasks ORDER BY sort_order ASC, created_at ASC",
            )
            .map_err(|e| format!("Prepare load_tasks: {}", e))?;

        let rows = stmt
            .query_map([], |row| {
                Ok(TaskRow {
                    id: row.get(0)?,
                    title: row.get(1)?,
                    note: row.get::<_, String>(2).unwrap_or_default(),
                    module: row.get(3)?,
                    status: row.get(4)?,
                    priority: row.get(5)?,
                    note_color: row.get(6)?,
                    owner: row.get::<_, String>(7).unwrap_or_else(|_| "我".into()),
                    start: row.get(8)?,
                    end: row.get(9)?,
                    order: row.get(10)?,
                    deleted_at: row.get(11)?,
                    created_at: Some(row.get(12)?),
                    updated_at: Some(row.get(13)?),
                    version: Some(row.get(14)?),
                    last_modified_by: Some(row.get(15)?),
                    sync_status: Some(row.get(16)?),
                })
            })
            .map_err(|e| format!("Query tasks: {}", e))?;

        let mut tasks = Vec::new();
        for row in rows {
            tasks.push(row.map_err(|e| format!("Row error: {}", e))?);
        }
        Ok(tasks)
    }

    pub fn save_tasks(&self, tasks: &[TaskRow]) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();

        for task in tasks {
            let existing = Self::load_task_by_id(&conn, &task.id)?;
            let changed = existing
                .as_ref()
                .map(|row| Self::task_business_changed(row, task))
                .unwrap_or(false);
            let incoming_updated_at = task.updated_at.clone();
            let existing_updated_at = existing.as_ref().and_then(|row| row.updated_at.clone());
            let has_explicit_remote_metadata =
                incoming_updated_at.is_some() && incoming_updated_at != existing_updated_at;

            let created_at = task
                .created_at
                .clone()
                .or_else(|| existing.as_ref().and_then(|row| row.created_at.clone()))
                .unwrap_or_else(|| now.clone());
            let updated_at = if changed && !has_explicit_remote_metadata {
                now.clone()
            } else {
                task.updated_at
                    .clone()
                    .or_else(|| existing.as_ref().and_then(|row| row.updated_at.clone()))
                    .unwrap_or_else(|| now.clone())
            };
            let version = if changed && !has_explicit_remote_metadata {
                existing
                    .as_ref()
                    .and_then(|row| row.version)
                    .unwrap_or(1)
                    .saturating_add(1)
            } else {
                task.version
                    .or_else(|| existing.as_ref().and_then(|row| row.version))
                    .unwrap_or(1)
            };
            let last_modified_by = if changed && !has_explicit_remote_metadata {
                task.last_modified_by
                    .clone()
                    .or_else(|| existing.as_ref().and_then(|row| row.last_modified_by.clone()))
                    .unwrap_or_else(|| "local_user".into())
            } else {
                task.last_modified_by
                    .clone()
                    .or_else(|| existing.as_ref().and_then(|row| row.last_modified_by.clone()))
                    .unwrap_or_else(|| "local_user".into())
            };
            let sync_status = task
                .sync_status
                .clone()
                .or_else(|| existing.as_ref().and_then(|row| row.sync_status.clone()))
                .unwrap_or_else(|| "synced".into());

            conn.execute(
                "INSERT INTO tasks (id, title, description, module, status, priority, note_color,
                                   owner_name, start_date, due_date, sort_order, deleted_at,
                                   created_at, updated_at, version, last_modified_by, sync_status)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16, ?17)
                 ON CONFLICT(id) DO UPDATE SET
                     title = excluded.title,
                     description = excluded.description,
                     module = excluded.module,
                     status = excluded.status,
                     priority = excluded.priority,
                     note_color = excluded.note_color,
                     owner_name = excluded.owner_name,
                     start_date = excluded.start_date,
                     due_date = excluded.due_date,
                     sort_order = excluded.sort_order,
                     deleted_at = excluded.deleted_at,
                     updated_at = excluded.updated_at,
                     version = excluded.version,
                     last_modified_by = excluded.last_modified_by,
                     sync_status = excluded.sync_status",
                rusqlite::params![
                    task.id,
                    task.title,
                    task.note,
                    task.module,
                    task.status,
                    task.priority,
                    task.note_color,
                    task.owner,
                    task.start,
                    task.end,
                    task.order,
                    task.deleted_at,
                    created_at,
                    updated_at,
                    version,
                    last_modified_by,
                    sync_status,
                ],
            )
            .map_err(|e| format!("Save task '{}': {}", task.id, e))?;
        }
        Ok(())
    }

    fn load_task_by_id(conn: &Connection, id: &str) -> Result<Option<TaskRow>, String> {
        conn.query_row(
            "SELECT id, title, description, module, status, priority, note_color,
                    owner_name, start_date, due_date, sort_order, deleted_at,
                    created_at, updated_at, version, last_modified_by, sync_status
             FROM tasks WHERE id = ?1",
            rusqlite::params![id],
            |row| {
                Ok(TaskRow {
                    id: row.get(0)?,
                    title: row.get(1)?,
                    note: row.get::<_, String>(2).unwrap_or_default(),
                    module: row.get(3)?,
                    status: row.get(4)?,
                    priority: row.get(5)?,
                    note_color: row.get(6)?,
                    owner: row.get::<_, String>(7).unwrap_or_else(|_| "我".into()),
                    start: row.get(8)?,
                    end: row.get(9)?,
                    order: row.get(10)?,
                    deleted_at: row.get(11)?,
                    created_at: Some(row.get(12)?),
                    updated_at: Some(row.get(13)?),
                    version: Some(row.get(14)?),
                    last_modified_by: Some(row.get(15)?),
                    sync_status: Some(row.get(16)?),
                })
            },
        )
        .optional()
        .map_err(|e| format!("Load existing task '{}': {}", id, e))
    }

    fn task_business_changed(existing: &TaskRow, next: &TaskRow) -> bool {
        existing.title != next.title
            || existing.note != next.note
            || existing.module != next.module
            || existing.status != next.status
            || existing.priority != next.priority
            || existing.note_color != next.note_color
            || existing.owner != next.owner
            || existing.start != next.start
            || existing.end != next.end
            || existing.order != next.order
            || existing.deleted_at != next.deleted_at
    }

    pub fn load_modules(&self) -> Result<Vec<String>, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let mut stmt = conn
            .prepare(
                "SELECT name FROM modules WHERE deleted_at IS NULL ORDER BY sort_order ASC",
            )
            .map_err(|e| format!("Prepare load_modules: {}", e))?;

        let rows = stmt
            .query_map([], |row| row.get::<_, String>(0))
            .map_err(|e| format!("Query modules: {}", e))?;

        let mut modules = Vec::new();
        for row in rows {
            modules.push(row.map_err(|e| format!("Row error: {}", e))?);
        }
        Ok(modules)
    }

    pub fn load_module_records(&self) -> Result<Vec<ModuleRow>, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let mut stmt = conn
            .prepare(
                "SELECT id, name, sort_order, created_at, updated_at, deleted_at
                 FROM modules WHERE deleted_at IS NULL ORDER BY sort_order ASC",
            )
            .map_err(|e| format!("Prepare load_module_records: {}", e))?;

        let rows = stmt
            .query_map([], |row| {
                Ok(ModuleRow {
                    id: row.get(0)?,
                    name: row.get(1)?,
                    sort_order: row.get(2)?,
                    created_at: row.get(3)?,
                    updated_at: row.get(4)?,
                    deleted_at: row.get(5)?,
                })
            })
            .map_err(|e| format!("Query module records: {}", e))?;

        let mut modules = Vec::new();
        for row in rows {
            modules.push(row.map_err(|e| format!("Row error: {}", e))?);
        }
        Ok(modules)
    }

    pub fn save_modules(&self, module_names: &[String]) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();

        // Soft-delete existing modules not in the new list
        let placeholders: Vec<String> = module_names.iter().enumerate().map(|(i, _)| format!("?{}", i + 1)).collect();
        let sql = format!(
            "UPDATE modules SET deleted_at = ? WHERE deleted_at IS NULL AND name NOT IN ({})",
            placeholders.join(",")
        );
        let mut params: Vec<Box<dyn rusqlite::types::ToSql>> = Vec::new();
        params.push(Box::new(now.clone()));
        for name in module_names {
            params.push(Box::new(name.clone()));
        }
        let param_refs: Vec<&dyn rusqlite::types::ToSql> = params.iter().map(|p| p.as_ref()).collect();
        conn.execute(&sql, param_refs.as_slice())
            .map_err(|e| format!("Soft-delete modules: {}", e))?;

        // Restore deleted modules that are in the new list
        let restore_placeholders: Vec<String> = module_names.iter().enumerate().map(|(i, _)| format!("?{}", i + 1)).collect();
        let restore_sql = format!(
            "UPDATE modules SET deleted_at = NULL, updated_at = ? WHERE name IN ({})",
            restore_placeholders.join(",")
        );
        let mut restore_params: Vec<Box<dyn rusqlite::types::ToSql>> = Vec::new();
        restore_params.push(Box::new(now.clone()));
        for name in module_names {
            restore_params.push(Box::new(name.clone()));
        }
        let restore_refs: Vec<&dyn rusqlite::types::ToSql> = restore_params.iter().map(|p| p.as_ref()).collect();
        conn.execute(&restore_sql, restore_refs.as_slice())
            .map_err(|e| format!("Restore modules: {}", e))?;

        // Upsert modules in order
        for (i, name) in module_names.iter().enumerate() {
            let module_id = uuid::Uuid::new_v4().to_string();
            conn.execute(
                "INSERT INTO modules (id, name, sort_order, created_at, updated_at)
                 VALUES (?1, ?2, ?3, ?4, ?4)
                 ON CONFLICT(name) DO UPDATE SET
                     sort_order = excluded.sort_order,
                     updated_at = excluded.updated_at,
                     deleted_at = NULL",
                rusqlite::params![module_id, name, (i as f64 + 1.0) * 10.0, now],
            )
            .map_err(|e| format!("Upsert module '{}': {}", name, e))?;
        }

        Ok(())
    }

    pub fn save_module_records(
        &self,
        module_records: &[ModuleRow],
        module_names: &[String],
    ) -> Result<(), String> {
        self.save_modules(module_names)?;
        if module_records.is_empty() {
            return Ok(());
        }

        let active_names: HashSet<&str> = module_names.iter().map(String::as_str).collect();
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();

        for module in module_records.iter().filter(|module| active_names.contains(module.name.as_str())) {
            let created_at = module.created_at.clone().unwrap_or_else(|| now.clone());
            let updated_at = module.updated_at.clone().unwrap_or_else(|| created_at.clone());
            conn.execute(
                "INSERT INTO modules (id, name, sort_order, created_at, updated_at, deleted_at)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6)
                 ON CONFLICT(name) DO UPDATE SET
                     id = excluded.id,
                     sort_order = excluded.sort_order,
                     created_at = excluded.created_at,
                     updated_at = excluded.updated_at,
                     deleted_at = excluded.deleted_at",
                rusqlite::params![
                    module.id,
                    module.name,
                    module.sort_order,
                    created_at,
                    updated_at,
                    module.deleted_at,
                ],
            )
            .map_err(|e| format!("Upsert module record '{}': {}", module.name, e))?;
        }

        Ok(())
    }

    // ── Daily board placements ──────────────────────────────

    pub fn load_daily_placements(&self, date: &str) -> Result<Vec<DailyPlacementRow>, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let mut stmt = conn
            .prepare(
                "SELECT id, task_id, date, sort_order, created_at, updated_at, deleted_at
                 FROM daily_task_placements
                 WHERE date = ?1 AND deleted_at IS NULL
                 ORDER BY sort_order ASC, created_at ASC",
            )
            .map_err(|e| format!("Prepare load_daily_placements: {}", e))?;

        let rows = stmt
            .query_map(rusqlite::params![date], |row| {
                Ok(DailyPlacementRow {
                    id: row.get(0)?,
                    task_id: row.get(1)?,
                    date: row.get(2)?,
                    sort_order: row.get(3)?,
                    created_at: row.get(4)?,
                    updated_at: row.get(5)?,
                    deleted_at: row.get(6)?,
                })
            })
            .map_err(|e| format!("Query daily placements: {}", e))?;

        let mut placements = Vec::new();
        for row in rows {
            placements.push(row.map_err(|e| format!("Row error: {}", e))?);
        }
        Ok(placements)
    }

    pub fn add_daily_placement(&self, date: &str, task_id: &str) -> Result<DailyPlacementRow, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();

        if let Some(existing) = Self::find_active_daily_placement(&conn, date, task_id)? {
            return Ok(existing);
        }

        let max_order: i64 = conn
            .query_row(
                "SELECT COALESCE(MAX(sort_order), 0)
                 FROM daily_task_placements
                 WHERE date = ?1 AND deleted_at IS NULL",
                rusqlite::params![date],
                |row| row.get(0),
            )
            .map_err(|e| format!("Read daily max order: {}", e))?;

        if let Some(deleted) = Self::find_deleted_daily_placement(&conn, date, task_id)? {
            conn.execute(
                "UPDATE daily_task_placements
                 SET deleted_at = NULL, sort_order = ?1, updated_at = ?2
                 WHERE id = ?3",
                rusqlite::params![max_order + 10, now, deleted.id],
            )
            .map_err(|e| format!("Restore daily placement: {}", e))?;
            return Self::find_active_daily_placement(&conn, date, task_id)?
                .ok_or_else(|| "Restored daily placement not found".to_string());
        }

        let id = uuid::Uuid::new_v4().to_string();
        conn.execute(
            "INSERT INTO daily_task_placements
             (id, task_id, date, sort_order, created_at, updated_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?5)",
            rusqlite::params![id, task_id, date, max_order + 10, now],
        )
        .map_err(|e| format!("Insert daily placement: {}", e))?;

        Self::find_active_daily_placement(&conn, date, task_id)?
            .ok_or_else(|| "Inserted daily placement not found".to_string())
    }

    pub fn remove_daily_placement(&self, date: &str, task_id: &str) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        conn.execute(
            "UPDATE daily_task_placements
             SET deleted_at = ?1, updated_at = ?1
             WHERE date = ?2 AND task_id = ?3 AND deleted_at IS NULL",
            rusqlite::params![now, date, task_id],
        )
        .map_err(|e| format!("Remove daily placement: {}", e))?;
        Ok(())
    }

    pub fn reorder_daily_placements(&self, date: &str, task_ids: &[String]) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        for (index, task_id) in task_ids.iter().enumerate() {
            conn.execute(
                "UPDATE daily_task_placements
                 SET sort_order = ?1, updated_at = ?2
                 WHERE date = ?3 AND task_id = ?4 AND deleted_at IS NULL",
                rusqlite::params![(index as i64 + 1) * 10, now, date, task_id],
            )
            .map_err(|e| format!("Reorder daily placement '{}': {}", task_id, e))?;
        }
        Ok(())
    }

    pub fn replace_daily_placements_from_sync(&self, placements: &[DailyPlacementRow]) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        let active_ids: Vec<String> = placements
            .iter()
            .filter(|placement| placement.deleted_at.is_none())
            .map(|placement| placement.id.clone())
            .collect();

        if active_ids.is_empty() {
            conn.execute(
                "UPDATE daily_task_placements
                 SET deleted_at = ?1, updated_at = ?1
                 WHERE deleted_at IS NULL",
                rusqlite::params![now],
            )
            .map_err(|e| format!("Soft-delete local daily placements from sync: {}", e))?;
        } else {
            let placeholders = active_ids.iter().map(|_| "?").collect::<Vec<_>>().join(",");
            let sql = format!(
                "UPDATE daily_task_placements
                 SET deleted_at = ?1, updated_at = ?1
                 WHERE deleted_at IS NULL AND id NOT IN ({})",
                placeholders
            );
            let mut params: Vec<Box<dyn rusqlite::types::ToSql>> = Vec::new();
            params.push(Box::new(now));
            for id in active_ids {
                params.push(Box::new(id));
            }
            let param_refs: Vec<&dyn rusqlite::types::ToSql> = params.iter().map(|param| param.as_ref()).collect();
            conn.execute(&sql, param_refs.as_slice())
                .map_err(|e| format!("Replace local daily placements from sync: {}", e))?;
        }

        Self::upsert_daily_placement_rows(&conn, placements)
    }

    pub fn upsert_daily_placements(&self, placements: &[DailyPlacementRow]) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        Self::upsert_daily_placement_rows(&conn, placements)
    }

    fn upsert_daily_placement_rows(conn: &Connection, placements: &[DailyPlacementRow]) -> Result<(), String> {
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        for placement in placements {
            if placement.deleted_at.is_none() {
                conn.execute(
                    "UPDATE daily_task_placements
                     SET deleted_at = ?1, updated_at = ?1
                     WHERE date = ?2 AND task_id = ?3 AND id != ?4 AND deleted_at IS NULL",
                    rusqlite::params![now, placement.date, placement.task_id, placement.id],
                )
                .map_err(|e| format!("Soft-delete duplicate daily placement '{}': {}", placement.id, e))?;
            }

            conn.execute(
                "INSERT INTO daily_task_placements
                 (id, task_id, date, sort_order, created_at, updated_at, deleted_at)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
                 ON CONFLICT(id) DO UPDATE SET
                     task_id = excluded.task_id,
                     date = excluded.date,
                     sort_order = excluded.sort_order,
                     created_at = excluded.created_at,
                     updated_at = excluded.updated_at,
                     deleted_at = excluded.deleted_at",
                rusqlite::params![
                    placement.id,
                    placement.task_id,
                    placement.date,
                    placement.sort_order,
                    placement.created_at,
                    placement.updated_at,
                    placement.deleted_at,
                ],
            )
            .map_err(|e| format!("Upsert daily placement '{}': {}", placement.id, e))?;
        }

        Ok(())
    }

    fn find_active_daily_placement(
        conn: &Connection,
        date: &str,
        task_id: &str,
    ) -> Result<Option<DailyPlacementRow>, String> {
        Self::find_daily_placement(conn, date, task_id, true)
    }

    fn find_deleted_daily_placement(
        conn: &Connection,
        date: &str,
        task_id: &str,
    ) -> Result<Option<DailyPlacementRow>, String> {
        Self::find_daily_placement(conn, date, task_id, false)
    }

    fn find_daily_placement(
        conn: &Connection,
        date: &str,
        task_id: &str,
        active: bool,
    ) -> Result<Option<DailyPlacementRow>, String> {
        let deleted_clause = if active { "deleted_at IS NULL" } else { "deleted_at IS NOT NULL" };
        let sql = format!(
            "SELECT id, task_id, date, sort_order, created_at, updated_at, deleted_at
             FROM daily_task_placements
             WHERE date = ?1 AND task_id = ?2 AND {}
             ORDER BY updated_at DESC
             LIMIT 1",
            deleted_clause
        );
        conn.query_row(&sql, rusqlite::params![date, task_id], |row| {
            Ok(DailyPlacementRow {
                id: row.get(0)?,
                task_id: row.get(1)?,
                date: row.get(2)?,
                sort_order: row.get(3)?,
                created_at: row.get(4)?,
                updated_at: row.get(5)?,
                deleted_at: row.get(6)?,
            })
        })
        .optional()
        .map_err(|e| format!("Find daily placement: {}", e))
    }

    // ── Task canvas ────────────────────────────────────────

    pub fn load_canvas_items(&self, task_id: &str) -> Result<Vec<CanvasItemRow>, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let mut stmt = conn
            .prepare(
                "SELECT id, task_id, item_type, text_content, image_path,
                        x, y, width, height, z_index, rotation,
                        text_font_size, text_color, text_bold, text_italic, text_alignment, group_id,
                        created_at, updated_at, deleted_at
                 FROM task_canvas_items
                 WHERE task_id = ?1 AND deleted_at IS NULL
                 ORDER BY z_index ASC, created_at ASC",
            )
            .map_err(|e| format!("Prepare load_canvas_items: {}", e))?;

        let rows = stmt
            .query_map(rusqlite::params![task_id], |row| Self::canvas_item_from_row(row))
            .map_err(|e| format!("Query canvas items: {}", e))?;

        let mut items = Vec::new();
        for row in rows {
            items.push(row.map_err(|e| format!("Canvas row error: {}", e))?);
        }
        Ok(items)
    }

    pub fn add_canvas_text_item(
        &self,
        task_id: &str,
        text_content: &str,
        x: f64,
        y: f64,
    ) -> Result<CanvasItemRow, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        let id = uuid::Uuid::new_v4().to_string();
        let max_z = Self::max_canvas_z_index(&conn, task_id)?;

        conn.execute(
            "INSERT INTO task_canvas_items
             (id, task_id, item_type, text_content, image_path,
              x, y, width, height, z_index, rotation,
              text_font_size, text_color, text_bold, text_italic, text_alignment,
              group_id, created_at, updated_at, deleted_at)
             VALUES (?1, ?2, 'text', ?3, NULL,
                     ?4, ?5, 260, 120, ?6, 0,
                     17, '#1F1F1F', 0, 0, 'left',
                     NULL, ?7, ?7, NULL)",
            rusqlite::params![id, task_id, text_content, x, y, max_z + 10, now],
        )
        .map_err(|e| format!("Insert text canvas item: {}", e))?;

        Self::find_canvas_item_by_id(&conn, &id)?
            .ok_or_else(|| "Inserted text canvas item not found".to_string())
    }

    pub fn add_canvas_image_item(
        &self,
        task_id: &str,
        image_path: &str,
        x: f64,
        y: f64,
    ) -> Result<CanvasItemRow, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        let id = uuid::Uuid::new_v4().to_string();
        let max_z = Self::max_canvas_z_index(&conn, task_id)?;

        conn.execute(
            "INSERT INTO task_canvas_items
             (id, task_id, item_type, text_content, image_path,
              x, y, width, height, z_index, rotation,
              text_font_size, text_color, text_bold, text_italic, text_alignment,
              group_id, created_at, updated_at, deleted_at)
             VALUES (?1, ?2, 'image', NULL, ?3,
                     ?4, ?5, 280, 180, ?6, 0,
                     17, '#1F1F1F', 0, 0, 'left',
                     NULL, ?7, ?7, NULL)",
            rusqlite::params![id, task_id, image_path, x, y, max_z + 10, now],
        )
        .map_err(|e| format!("Insert image canvas item: {}", e))?;

        Self::find_canvas_item_by_id(&conn, &id)?
            .ok_or_else(|| "Inserted image canvas item not found".to_string())
    }

    pub fn update_canvas_item(&self, item: &CanvasItemRow) -> Result<CanvasItemRow, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        conn.execute(
            "UPDATE task_canvas_items
             SET task_id = ?1, item_type = ?2, text_content = ?3, image_path = ?4,
                 x = ?5, y = ?6, width = ?7, height = ?8,
                 z_index = ?9, rotation = ?10,
                 text_font_size = ?11, text_color = ?12, text_bold = ?13,
                 text_italic = ?14, text_alignment = ?15, group_id = ?16,
                 updated_at = ?17
             WHERE id = ?18 AND deleted_at IS NULL",
            rusqlite::params![
                item.task_id,
                item.item_type,
                item.text_content,
                item.image_path,
                item.x,
                item.y,
                item.width,
                item.height,
                item.z_index,
                item.rotation,
                item.text_font_size,
                item.text_color,
                if item.text_bold { 1 } else { 0 },
                if item.text_italic { 1 } else { 0 },
                item.text_alignment,
                item.group_id,
                now,
                item.id
            ],
        )
        .map_err(|e| format!("Update canvas item '{}': {}", item.id, e))?;

        Self::find_canvas_item_by_id(&conn, &item.id)?
            .ok_or_else(|| "Updated canvas item not found".to_string())
    }

    pub fn remove_canvas_item(&self, id: &str) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        conn.execute(
            "UPDATE task_canvas_items
             SET deleted_at = ?1, updated_at = ?1
             WHERE id = ?2 AND deleted_at IS NULL",
            rusqlite::params![now, id],
        )
        .map_err(|e| format!("Remove canvas item '{}': {}", id, e))?;
        Ok(())
    }

    fn max_canvas_z_index(conn: &Connection, task_id: &str) -> Result<i64, String> {
        conn.query_row(
            "SELECT COALESCE(MAX(z_index), 0)
             FROM task_canvas_items
             WHERE task_id = ?1 AND deleted_at IS NULL",
            rusqlite::params![task_id],
            |row| row.get(0),
        )
        .map_err(|e| format!("Read canvas z-index: {}", e))
    }

    fn find_canvas_item_by_id(
        conn: &Connection,
        id: &str,
    ) -> Result<Option<CanvasItemRow>, String> {
        conn.query_row(
            "SELECT id, task_id, item_type, text_content, image_path,
                    x, y, width, height, z_index, rotation,
                    text_font_size, text_color, text_bold, text_italic, text_alignment, group_id,
                    created_at, updated_at, deleted_at
             FROM task_canvas_items
             WHERE id = ?1 AND deleted_at IS NULL
             LIMIT 1",
            rusqlite::params![id],
            |row| Self::canvas_item_from_row(row),
        )
        .optional()
        .map_err(|e| format!("Find canvas item: {}", e))
    }

    fn canvas_item_from_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<CanvasItemRow> {
        Ok(CanvasItemRow {
            id: row.get(0)?,
            task_id: row.get(1)?,
            item_type: row.get(2)?,
            text_content: row.get(3)?,
            image_path: row.get(4)?,
            x: row.get(5)?,
            y: row.get(6)?,
            width: row.get(7)?,
            height: row.get(8)?,
            z_index: row.get(9)?,
            rotation: row.get(10)?,
            text_font_size: row.get(11)?,
            text_color: row.get(12)?,
            text_bold: row.get::<_, i64>(13)? != 0,
            text_italic: row.get::<_, i64>(14)? != 0,
            text_alignment: row.get(15)?,
            group_id: row.get(16)?,
            created_at: row.get(17)?,
            updated_at: row.get(18)?,
            deleted_at: row.get(19)?,
        })
    }

    // ── Backup ──────────────────────────────────────────────

    /// VACUUM INTO a consistent snapshot at an explicit path (used by the
    /// automatic daily backup and by callers that need a custom filename).
    pub fn backup_to_path(&self, backup_path: &std::path::Path) -> Result<BackupInfo, String> {
        if let Some(parent) = backup_path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("Failed to create backup dir: {}", e))?;
        }
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        conn.execute_batch(&format!("VACUUM INTO '{}'", backup_path.to_string_lossy()))
            .map_err(|e| format!("Backup failed: {}", e))?;
        drop(conn);

        validate_backup_extended_tables(backup_path)?;

        let file_size = std::fs::metadata(backup_path)
            .map(|m| m.len())
            .unwrap_or(0);
        let file_name = backup_path
            .file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .to_string();
        Ok(BackupInfo {
            file_name,
            path: backup_path.to_string_lossy().to_string(),
            file_size,
            created_at: chrono::Local::now().format("%Y%m%d-%H%M%S").to_string(),
        })
    }

    pub fn create_manual_backup(&self) -> Result<BackupInfo, String> {
        let path = db_path()?;
        let backup_dir = path.parent().unwrap().join("backups");
        std::fs::create_dir_all(&backup_dir)
            .map_err(|e| format!("Failed to create backup dir: {}", e))?;

        let now = chrono::Local::now().format("%Y%m%d-%H%M%S").to_string();
        let backup_path = backup_dir.join(format!("seqra-manual-{}.sqlite", now));

        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        conn.execute_batch(&format!("VACUUM INTO '{}'", backup_path.to_string_lossy()))
            .map_err(|e| format!("Backup failed: {}", e))?;
        drop(conn);

        validate_backup_extended_tables(&backup_path)?;

        self.prune_backups(14)?;

        let file_size = std::fs::metadata(&backup_path)
            .map(|m| m.len())
            .unwrap_or(0);

        Ok(BackupInfo {
            file_name: backup_path
                .file_name()
                .unwrap()
                .to_string_lossy()
                .to_string(),
            path: backup_path.to_string_lossy().to_string(),
            file_size,
            created_at: now,
        })
    }

    pub fn restore_sqlite_backup(&self, backup_path: &str) -> Result<BackupInfo, String> {
        let source = PathBuf::from(backup_path);
        self.validate_backup_file(&source)?;

        let pre_restore = self.create_pre_restore_backup()?;
        let main_path = db_path()?;
        let wal_path = sibling_with_suffix(&main_path, "-wal");
        let shm_path = sibling_with_suffix(&main_path, "-shm");

        {
            let mut conn_guard = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
            conn_guard
                .execute_batch("PRAGMA wal_checkpoint(TRUNCATE);")
                .map_err(|e| format!("Checkpoint before restore failed: {}", e))?;

            let placeholder = Connection::open_in_memory()
                .map_err(|e| format!("Create temporary connection failed: {}", e))?;
            let old_conn = std::mem::replace(&mut *conn_guard, placeholder);
            drop(old_conn);

            let replace_result = (|| -> Result<(), String> {
                let _ = std::fs::remove_file(&wal_path);
                let _ = std::fs::remove_file(&shm_path);
                std::fs::copy(&source, &main_path)
                    .map_err(|e| format!("Copy backup into main database failed: {}", e))?;
                Ok(())
            })();

            let reopened = Connection::open(&main_path)
                .map_err(|e| format!("Reopen SQLite after restore failed: {}", e))?;
            reopened
                .execute_batch("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;")
                .map_err(|e| format!("Restore pragmas failed: {}", e))?;
            *conn_guard = reopened;

            replace_result?;
        }

        self.create_schema()?;
        self.validate_main_database()?;
        Ok(pre_restore)
    }

    pub fn list_backups(&self) -> Result<Vec<BackupInfo>, String> {
        let path = db_path()?;
        let backup_dir = path.parent().unwrap().join("backups");
        if !backup_dir.exists() {
            return Ok(Vec::new());
        }

        let mut infos = Vec::new();
        let entries = std::fs::read_dir(&backup_dir)
            .map_err(|e| format!("Failed to read backup dir: {}", e))?;

        for entry in entries.flatten() {
            let file_name = entry.file_name().to_string_lossy().to_string();
            if !file_name.ends_with(".sqlite") {
                continue;
            }
            let metadata = entry.metadata().ok();
            let created_at = metadata
                .as_ref()
                .and_then(|m| m.modified().ok())
                .map(format_system_time)
                .unwrap_or_default();
            infos.push(BackupInfo {
                file_name,
                path: entry.path().to_string_lossy().to_string(),
                file_size: metadata.as_ref().map(|m| m.len()).unwrap_or(0),
                created_at,
            });
        }

        infos.sort_by(|a, b| b.file_name.cmp(&a.file_name));
        Ok(infos)
    }

    fn create_pre_restore_backup(&self) -> Result<BackupInfo, String> {
        let path = db_path()?;
        let backup_dir = path.parent().unwrap().join("backups");
        std::fs::create_dir_all(&backup_dir)
            .map_err(|e| format!("Failed to create backup dir: {}", e))?;

        let now = chrono::Local::now().format("%Y%m%d-%H%M%S").to_string();
        let backup_path = backup_dir.join(format!("seqra-before-restore-{}.sqlite", now));

        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        conn.execute("VACUUM INTO ?1", rusqlite::params![backup_path.to_string_lossy().to_string()])
            .map_err(|e| format!("Pre-restore backup failed: {}", e))?;
        drop(conn);

        let file_size = std::fs::metadata(&backup_path)
            .map(|m| m.len())
            .unwrap_or(0);

        Ok(BackupInfo {
            file_name: backup_path
                .file_name()
                .unwrap()
                .to_string_lossy()
                .to_string(),
            path: backup_path.to_string_lossy().to_string(),
            file_size,
            created_at: now,
        })
    }

    fn validate_backup_file(&self, path: &Path) -> Result<(), String> {
        if !path.exists() {
            return Err("备份文件不存在".into());
        }
        if path.extension().and_then(|ext| ext.to_str()) != Some("sqlite") {
            return Err("备份文件必须是 .sqlite 文件".into());
        }

        let conn = Connection::open_with_flags(
            path,
            OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_URI,
        )
        .map_err(|e| format!("Open backup failed: {}", e))?;

        validate_connection(&conn)
    }

    fn validate_main_database(&self) -> Result<(), String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        validate_extended_connection(&conn)
    }

    fn prune_backups(&self, keep: usize) -> Result<(), String> {
        let all = self.list_backups()?;
        if all.len() <= keep {
            return Ok(());
        }
        for info in all.iter().skip(keep) {
            let _ = std::fs::remove_file(&info.path);
        }
        Ok(())
    }
}

fn validate_connection(conn: &Connection) -> Result<(), String> {
    let integrity: String = conn
        .query_row("PRAGMA integrity_check", [], |row| row.get(0))
        .map_err(|e| format!("Integrity check failed: {}", e))?;
    if integrity != "ok" {
        return Err(format!("SQLite integrity check failed: {}", integrity));
    }

    for table in ["users", "projects", "tasks", "modules", "sync_state"] {
        require_table(conn, table)?;
    }
    Ok(())
}

fn validate_extended_connection(conn: &Connection) -> Result<(), String> {
    validate_connection(conn)?;
    for table in ["daily_task_placements", "task_canvas_items"] {
        require_table(conn, table)?;
    }
    Ok(())
}

fn validate_backup_extended_tables(path: &Path) -> Result<(), String> {
    let conn = Connection::open_with_flags(
        path,
        OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_URI,
    )
    .map_err(|e| format!("Open new backup for extended validation failed: {}", e))?;
    validate_extended_connection(&conn)
}

fn require_table(conn: &Connection, table: &str) -> Result<(), String> {
    let exists: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = ?1",
            rusqlite::params![table],
            |row| row.get(0),
        )
        .map_err(|e| format!("Check table '{}': {}", table, e))?;
    if exists == 0 {
        return Err(format!("Backup missing required table '{}'", table));
    }
    Ok(())
}

fn sibling_with_suffix(path: &Path, suffix: &str) -> PathBuf {
    let mut value = path.as_os_str().to_os_string();
    value.push(suffix);
    PathBuf::from(value)
}

fn format_system_time(value: std::time::SystemTime) -> String {
    let datetime: chrono::DateTime<chrono::Local> = value.into();
    datetime.format("%Y-%m-%d %H:%M:%S").to_string()
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct BackupInfo {
    pub file_name: String,
    pub path: String,
    pub file_size: u64,
    pub created_at: String,
}

#[derive(Debug, Clone)]
pub struct DailyPlacementRow {
    pub id: String,
    pub task_id: String,
    pub date: String,
    pub sort_order: i64,
    pub created_at: String,
    pub updated_at: String,
    pub deleted_at: Option<String>,
}

#[derive(Debug, Clone)]
pub struct ModuleRow {
    pub id: String,
    pub name: String,
    pub sort_order: f64,
    pub created_at: Option<String>,
    pub updated_at: Option<String>,
    pub deleted_at: Option<String>,
}

#[derive(Debug, Clone)]
pub struct CanvasItemRow {
    pub id: String,
    pub task_id: String,
    pub item_type: String,
    pub text_content: Option<String>,
    pub image_path: Option<String>,
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
    pub z_index: i64,
    pub rotation: f64,
    pub text_font_size: f64,
    pub text_color: String,
    pub text_bold: bool,
    pub text_italic: bool,
    pub text_alignment: String,
    pub group_id: Option<String>,
    pub created_at: String,
    pub updated_at: String,
    pub deleted_at: Option<String>,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct TaskRow {
    pub id: String,
    pub title: String,
    #[serde(default)]
    pub note: String,
    pub module: String,
    pub status: String,
    pub priority: String,
    pub note_color: String,
    #[serde(default)]
    pub owner: String,
    pub start: String,
    pub end: String,
    pub order: f64,
    #[serde(default)]
    pub deleted_at: Option<String>,
    #[serde(default)]
    pub created_at: Option<String>,
    #[serde(default)]
    pub updated_at: Option<String>,
    #[serde(default)]
    pub version: Option<i64>,
    #[serde(default)]
    pub last_modified_by: Option<String>,
    #[serde(default)]
    pub sync_status: Option<String>,
}

fn db_path() -> Result<PathBuf, String> {
    let base = dirs_sys_path()?;
    Ok(base.join("Seqra").join("seqra.sqlite"))
}

pub fn canvas_assets_dir() -> Result<PathBuf, String> {
    let base = dirs_sys_path()?;
    Ok(base.join("Seqra").join("canvas-assets"))
}

fn legacy_db_path() -> PathBuf {
    let base = dirs_sys_path().unwrap_or_else(|_| PathBuf::from("."));
    base.join("小马排期").join("xiaoma-planner.sqlite")
}

#[cfg(target_os = "windows")]
fn dirs_sys_path() -> Result<PathBuf, String> {
    std::env::var("APPDATA")
        .map(PathBuf::from)
        .map_err(|_| "APPDATA not set".into())
}

#[cfg(not(target_os = "windows"))]
fn dirs_sys_path() -> Result<PathBuf, String> {
    let home = std::env::var("HOME").map_err(|_| "HOME not set")?;
    Ok(PathBuf::from(home).join("Library").join("Application Support"))
}
