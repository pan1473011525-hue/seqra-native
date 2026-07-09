use rusqlite::{Connection, OpenFlags, OptionalExtension};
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
        conn.execute_batch(super::schema::SCHEMA_SQL)
            .map_err(|e| format!("Schema init failed: {}", e))?;
        Self::migrate_canvas_owner_task_id(&conn)?;
        Ok(())
    }

    fn migrate_canvas_owner_task_id(conn: &Connection) -> Result<(), String> {
        let has_owner: bool = conn
            .prepare("PRAGMA table_info(task_canvas_items)")
            .map_err(|e| format!("Prepare canvas schema check: {}", e))?
            .query_map([], |row| row.get::<_, String>(1))
            .map_err(|e| format!("Read canvas schema: {}", e))?
            .filter_map(Result::ok)
            .any(|name| name == "owner_task_id");

        if !has_owner {
            conn.execute("ALTER TABLE task_canvas_items ADD COLUMN owner_task_id TEXT", [])
                .map_err(|e| format!("Add canvas owner_task_id: {}", e))?;
            conn.execute(
                "UPDATE task_canvas_items
                 SET owner_task_id = task_id
                 WHERE owner_task_id IS NULL OR owner_task_id = ''",
                [],
            )
            .map_err(|e| format!("Backfill canvas owner_task_id: {}", e))?;
        }

        conn.execute(
            "UPDATE task_canvas_items
             SET owner_task_id = task_id
             WHERE owner_task_id IS NULL OR owner_task_id = ''",
            [],
        )
        .map_err(|e| format!("Repair canvas owner_task_id: {}", e))?;
        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_task_canvas_items_owner_task_id
             ON task_canvas_items(owner_task_id)",
            [],
        )
        .map_err(|e| format!("Create canvas owner index: {}", e))?;
        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_task_canvas_items_owner_active
             ON task_canvas_items(owner_task_id, deleted_at, z_index)",
            [],
        )
        .map_err(|e| format!("Create canvas owner active index: {}", e))?;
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
                        created_at, updated_at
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
            conn.execute(
                "INSERT INTO tasks (id, title, description, module, status, priority, note_color,
                                   owner_name, start_date, due_date, sort_order, deleted_at,
                                   created_at, updated_at)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?13)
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
                     updated_at = excluded.updated_at",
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
                    now,
                ],
            )
            .map_err(|e| format!("Save task '{}': {}", task.id, e))?;
        }
        Ok(())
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

    pub fn load_canvas_items(&self, owner_task_id: &str) -> Result<Vec<CanvasItemRow>, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let mut stmt = conn
            .prepare(
                "SELECT id, owner_task_id, task_id, x, y, width, height, rotation, z_index,
                        created_at, updated_at, deleted_at
                 FROM task_canvas_items
                 WHERE owner_task_id = ?1 AND deleted_at IS NULL
                 ORDER BY z_index ASC, created_at ASC",
            )
            .map_err(|e| format!("Prepare load_canvas_items: {}", e))?;

        let rows = stmt
            .query_map(rusqlite::params![owner_task_id], |row| Self::canvas_item_from_row(row))
            .map_err(|e| format!("Query canvas items: {}", e))?;

        let mut items = Vec::new();
        for row in rows {
            items.push(row.map_err(|e| format!("Canvas row error: {}", e))?);
        }
        Ok(items)
    }

    pub fn add_canvas_item(&self, owner_task_id: &str, task_id: &str) -> Result<CanvasItemRow, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();

        if let Some(existing) = Self::find_active_canvas_item(&conn, owner_task_id, task_id)? {
            return Ok(existing);
        }

        let active_count: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM task_canvas_items WHERE owner_task_id = ?1 AND deleted_at IS NULL",
                rusqlite::params![owner_task_id],
                |row| row.get(0),
            )
            .map_err(|e| format!("Read canvas count: {}", e))?;
        let max_z: i64 = conn
            .query_row(
                "SELECT COALESCE(MAX(z_index), 0) FROM task_canvas_items WHERE owner_task_id = ?1 AND deleted_at IS NULL",
                rusqlite::params![owner_task_id],
                |row| row.get(0),
            )
            .map_err(|e| format!("Read canvas z-index: {}", e))?;

        let id = uuid::Uuid::new_v4().to_string();
        let stagger = ((active_count % 8) as f64) * 28.0;
        conn.execute(
            "INSERT INTO task_canvas_items
             (id, owner_task_id, task_id, x, y, width, height, rotation, z_index, created_at, updated_at)
             VALUES (?1, ?2, ?3, ?4, ?5, 250, 148, 0, ?6, ?7, ?7)",
            rusqlite::params![id, owner_task_id, task_id, 72.0 + stagger, 72.0 + stagger, max_z + 10, now],
        )
        .map_err(|e| format!("Insert canvas item: {}", e))?;

        Self::find_canvas_item_by_id(&conn, &id)?
            .ok_or_else(|| "Inserted canvas item not found".to_string())
    }

    pub fn update_canvas_item(&self, item: &CanvasItemRow) -> Result<CanvasItemRow, String> {
        let conn = self.conn.lock().map_err(|e| format!("Lock error: {}", e))?;
        let now = chrono::Local::now().format("%Y-%m-%dT%H:%M:%S%.3fZ").to_string();
        conn.execute(
            "UPDATE task_canvas_items
             SET x = ?1, y = ?2, width = ?3, height = ?4,
                 rotation = ?5, z_index = ?6, updated_at = ?7
             WHERE id = ?8 AND deleted_at IS NULL",
            rusqlite::params![
                item.x,
                item.y,
                item.width,
                item.height,
                item.rotation,
                item.z_index,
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

    fn find_active_canvas_item(
        conn: &Connection,
        owner_task_id: &str,
        task_id: &str,
    ) -> Result<Option<CanvasItemRow>, String> {
        conn.query_row(
            "SELECT id, owner_task_id, task_id, x, y, width, height, rotation, z_index,
                    created_at, updated_at, deleted_at
             FROM task_canvas_items
             WHERE owner_task_id = ?1 AND task_id = ?2 AND deleted_at IS NULL
             ORDER BY updated_at DESC
             LIMIT 1",
            rusqlite::params![owner_task_id, task_id],
            |row| Self::canvas_item_from_row(row),
        )
        .optional()
        .map_err(|e| format!("Find active canvas item: {}", e))
    }

    fn find_canvas_item_by_id(
        conn: &Connection,
        id: &str,
    ) -> Result<Option<CanvasItemRow>, String> {
        conn.query_row(
            "SELECT id, owner_task_id, task_id, x, y, width, height, rotation, z_index,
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
            owner_task_id: row.get(1)?,
            task_id: row.get(2)?,
            x: row.get(3)?,
            y: row.get(4)?,
            width: row.get(5)?,
            height: row.get(6)?,
            rotation: row.get(7)?,
            z_index: row.get(8)?,
            created_at: row.get(9)?,
            updated_at: row.get(10)?,
            deleted_at: row.get(11)?,
        })
    }

    // ── Backup ──────────────────────────────────────────────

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
        validate_connection(&conn)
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
pub struct CanvasItemRow {
    pub id: String,
    pub owner_task_id: String,
    pub task_id: String,
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
    pub rotation: f64,
    pub z_index: i64,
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
}

fn db_path() -> Result<PathBuf, String> {
    let base = dirs_sys_path()?;
    Ok(base.join("Seqra").join("seqra.sqlite"))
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
