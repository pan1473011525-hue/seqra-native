//! Seqra 2.0 storage boundary. Kept separate from the legacy planner store so
//! the React shell can be migrated screen-by-screen without ever translating
//! 2.0 records back into the former flat-module schema.
//!
//! Schema mirrors the macOS client (native-mac/Seqra/Data/SQLiteDatabase.swift
//! Seqra 2.0 schema) so data, sync contracts and future migrations stay in
//! lockstep with the reference implementation.
use rusqlite::{params, Connection, OptionalExtension, Transaction};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::path::PathBuf;
use std::sync::Mutex;

const SCHEMA: &str = r#"
PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS spaces (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
 color TEXT, icon TEXT NOT NULL DEFAULT 'folder',
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT,
 version INTEGER NOT NULL DEFAULT 1, sync_status TEXT NOT NULL DEFAULT 'synced', last_modified_by TEXT NOT NULL DEFAULT 'windows'
);
CREATE TABLE IF NOT EXISTS space_modules (
 id TEXT PRIMARY KEY, space_id TEXT NOT NULL, name TEXT NOT NULL, sort_order REAL NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT,
 version INTEGER NOT NULL DEFAULT 1, sync_status TEXT NOT NULL DEFAULT 'synced', last_modified_by TEXT NOT NULL DEFAULT 'windows',
 FOREIGN KEY(space_id) REFERENCES spaces(id)
);
CREATE TABLE IF NOT EXISTS tasks (
 id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
 status TEXT NOT NULL, priority TEXT NOT NULL, note_color TEXT NOT NULL,
 owner_id TEXT NOT NULL DEFAULT 'local_user', owner_name TEXT NOT NULL DEFAULT '我',
 start_date TEXT NOT NULL, due_date TEXT NOT NULL,
 sort_order REAL NOT NULL DEFAULT 0, space_id TEXT, space_module_id TEXT, cycle_id TEXT,
 parent_task_id TEXT, step_order REAL NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, purged_at TEXT,
 version INTEGER NOT NULL DEFAULT 1, sync_status TEXT NOT NULL DEFAULT 'synced', last_modified_by TEXT NOT NULL DEFAULT 'windows',
 FOREIGN KEY(space_id) REFERENCES spaces(id), FOREIGN KEY(space_module_id) REFERENCES space_modules(id)
);
CREATE TABLE IF NOT EXISTS cycles (
 id TEXT PRIMARY KEY, space_id TEXT NOT NULL, type TEXT NOT NULL,
 start_date TEXT NOT NULL, end_date TEXT NOT NULL,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
 FOREIGN KEY(space_id) REFERENCES spaces(id)
);
CREATE TABLE IF NOT EXISTS sync_state (
 id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL,
 local_version INTEGER NOT NULL DEFAULT 1, remote_version INTEGER,
 sync_status TEXT NOT NULL, last_synced_at TEXT, last_error TEXT, updated_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS task_revisions (
 id TEXT PRIMARY KEY, task_id TEXT NOT NULL, reason TEXT NOT NULL,
 snapshot_json TEXT NOT NULL, created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS task_folder_links (
 task_id TEXT PRIMARY KEY, folder_path TEXT NOT NULL,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
 FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS daily_task_placements (
 id TEXT PRIMARY KEY, date TEXT NOT NULL, task_id TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT,
 UNIQUE(date, task_id)
);
CREATE INDEX IF NOT EXISTS idx_v2_tasks_dates ON tasks(start_date, due_date);
CREATE INDEX IF NOT EXISTS idx_v2_tasks_space ON tasks(space_id, space_module_id, deleted_at);
CREATE INDEX IF NOT EXISTS idx_v2_tasks_parent ON tasks(parent_task_id, step_order, deleted_at);
CREATE INDEX IF NOT EXISTS idx_v2_cycles_space ON cycles(space_id, start_date, end_date);
CREATE INDEX IF NOT EXISTS idx_v2_revisions_task ON task_revisions(task_id, created_at DESC);
"#;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Space { pub id: String, pub name: String, #[serde(default)] pub description: String, #[serde(default)] pub color: Option<String>, #[serde(default)] pub icon: String, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String>, #[serde(default)] pub version: i64, #[serde(default)] pub sync_status: String, #[serde(default)] pub last_modified_by: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SpaceModule { pub id: String, pub space_id: String, pub name: String, #[serde(default)] pub sort_order: f64, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String>, #[serde(default)] pub version: i64, #[serde(default)] pub sync_status: String, #[serde(default)] pub last_modified_by: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Task { pub id: String, pub title: String, #[serde(default)] pub note: String, pub status: String, pub priority: String, pub note_color: String, #[serde(default)] pub owner_id: Option<String>, #[serde(default)] pub owner: String, pub start: String, pub end: String, #[serde(default)] pub order: f64, #[serde(default)] pub space_id: Option<String>, #[serde(default)] pub space_module_id: Option<String>, #[serde(default)] pub cycle_id: Option<String>, #[serde(default)] pub parent_task_id: Option<String>, #[serde(default)] pub step_order: f64, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String>, #[serde(default)] pub purged_at: Option<String>, #[serde(default)] pub version: i64, #[serde(default)] pub sync_status: String, #[serde(default)] pub last_modified_by: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Cycle { pub id: String, pub space_id: String, #[serde(rename = "type")] pub cycle_type: String, pub start_date: String, pub end_date: String, pub created_at: String, pub updated_at: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlannerV2Data { pub tasks: Vec<Task>, pub spaces: Vec<Space>, pub space_modules: Vec<SpaceModule>, #[serde(default)] pub cycles: Vec<Cycle> }

pub struct V2Database { conn: Mutex<Connection> }
impl V2Database {
 pub fn open() -> Result<Self,String> { let path = v2_path()?; if let Some(p)=path.parent(){std::fs::create_dir_all(p).map_err(|e|e.to_string())?}; let c=Connection::open(path).map_err(|e|e.to_string())?; c.execute_batch(SCHEMA).map_err(|e|format!("init v2 schema: {e}"))?; ensure_column(&c, "spaces", "color", "TEXT")?; ensure_column(&c, "spaces", "icon", "TEXT NOT NULL DEFAULT 'folder'")?; ensure_column(&c, "spaces", "sync_status", "TEXT NOT NULL DEFAULT 'synced'")?; ensure_column(&c, "space_modules", "sync_status", "TEXT NOT NULL DEFAULT 'synced'")?; ensure_column(&c, "tasks", "owner_id", "TEXT NOT NULL DEFAULT 'local_user'")?; ensure_column(&c, "tasks", "purged_at", "TEXT")?; Ok(Self{conn:Mutex::new(c)}) }
 /// One-shot migration from the legacy 1.x database (seqra.sqlite). Runs only
 /// when the v2 database is empty; maps legacy projects → spaces and legacy
 /// tasks → 2.0 tasks (project_id → space_id). The legacy flat module name is
 /// dropped, matching the macOS PlannerMigration behavior (2.0 has no global
 /// modules). The legacy file is never modified.
 pub fn migrate_from_legacy(&self, legacy_path: &std::path::Path) -> Result<usize, String> {
  let count: i64 = {
   let c = self.conn.lock().map_err(|e| e.to_string())?;
   c.query_row("SELECT COUNT(*) FROM tasks", [], |r| r.get(0)).map_err(|e| format!("v2 数据检查失败: {e}"))?
  };
  if count > 0 { return Err("v2 库已有数据，跳过迁移".into()); }
  let legacy = Connection::open(legacy_path).map_err(|e| format!("打开旧库失败: {e}"))?;

  let mut spaces: Vec<(String, String, Option<String>, String, String, Option<String>)> = Vec::new();
  if let Ok(mut stmt) = legacy.prepare("SELECT id,name,description,created_at,updated_at,deleted_at FROM projects") {
   let rows = stmt.query_map([], |r| Ok((r.get::<_,String>(0)?, r.get::<_,String>(1)?, r.get::<_,Option<String>>(2)?, r.get::<_,String>(3)?, r.get::<_,String>(4)?, r.get::<_,Option<String>>(5)?))).map_err(|e| e.to_string())?;
   for row in rows { spaces.push(row.map_err(|e| e.to_string())?); }
  }
  let mut tasks: Vec<(String, String, String, String, String, String, String, String, String, Option<String>, String, String, String, String, Option<String>, i64, String, String, f64)> = Vec::new();
  if let Ok(mut stmt) = legacy.prepare("SELECT id,title,description,status,priority,note_color,owner_id,owner_name,project_id,start_date,due_date,created_at,updated_at,deleted_at,version,last_modified_by,sync_status,sort_order FROM tasks") {
   let rows = stmt.query_map([], |r| Ok((r.get::<_,String>(0)?, r.get::<_,String>(1)?, r.get::<_,String>(2)?, r.get::<_,String>(3)?, r.get::<_,String>(4)?, r.get::<_,String>(5)?, r.get::<_,String>(6)?, r.get::<_,String>(7)?, r.get::<_,String>(8)?, r.get::<_,Option<String>>(9)?, r.get::<_,String>(10)?, r.get::<_,String>(11)?, r.get::<_,String>(12)?, r.get::<_,String>(13)?, r.get::<_,Option<String>>(14)?, r.get::<_,i64>(15)?, r.get::<_,String>(16)?, r.get::<_,String>(17)?, r.get::<_,f64>(18)?))).map_err(|e| e.to_string())?;
   for row in rows { tasks.push(row.map_err(|e| e.to_string())?); }
  }

  let mut c = self.conn.lock().map_err(|e| e.to_string())?;
  let tx = c.transaction().map_err(|e| e.to_string())?;
  for sp in &spaces {
   tx.execute("INSERT INTO spaces(id,name,description,color,icon,created_at,updated_at,deleted_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,NULL,'folder',?4,?5,?6,1,'synced','windows') ON CONFLICT(id) DO NOTHING",
    params![sp.0, sp.1, sp.2, sp.3, sp.4, sp.5]).map_err(|e| format!("迁移空间失败: {e}"))?;
  }
  for t in &tasks {
   tx.execute("INSERT INTO tasks(id,title,description,status,priority,note_color,owner_id,owner_name,start_date,due_date,sort_order,space_id,space_module_id,cycle_id,parent_task_id,step_order,created_at,updated_at,deleted_at,purged_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,NULL,NULL,NULL,0,?13,?14,?15,NULL,?16,?17,?18)",
    params![t.0, t.1, t.2, t.3, t.4, t.5, t.6, t.7, t.9, t.10, t.18, t.8, t.11, t.12, t.13, t.14, t.15, t.17]).map_err(|e| format!("迁移任务失败: {e}"))?;
  }
  tx.commit().map_err(|e| e.to_string())?;
  Ok(tasks.len())
 }
 pub fn load(&self)->Result<PlannerV2Data,String>{ let c=self.conn.lock().map_err(|e|e.to_string())?; Ok(PlannerV2Data{ spaces: query_spaces(&c)?, space_modules:query_modules(&c)?, tasks:query_tasks(&c)?, cycles:query_cycles(&c)? }) }
 pub fn save(&self,data:&PlannerV2Data)->Result<(),String>{ validate(data)?; let mut c=self.conn.lock().map_err(|e|e.to_string())?; let tx=c.transaction().map_err(|e|e.to_string())?; for s in &data.spaces { tx.execute("INSERT INTO spaces(id,name,description,color,icon,created_at,updated_at,deleted_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11) ON CONFLICT(id) DO UPDATE SET name=excluded.name,description=excluded.description,color=excluded.color,icon=excluded.icon,updated_at=excluded.updated_at,deleted_at=excluded.deleted_at,version=excluded.version,sync_status=excluded.sync_status,last_modified_by=excluded.last_modified_by",params![s.id,s.name,s.description,s.color,s.icon,s.created_at,s.updated_at,s.deleted_at,s.version,s.sync_status,s.last_modified_by]).map_err(|e|e.to_string())?; }
 for m in &data.space_modules { tx.execute("INSERT INTO space_modules(id,space_id,name,sort_order,created_at,updated_at,deleted_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10) ON CONFLICT(id) DO UPDATE SET space_id=excluded.space_id,name=excluded.name,sort_order=excluded.sort_order,updated_at=excluded.updated_at,deleted_at=excluded.deleted_at,version=excluded.version,sync_status=excluded.sync_status,last_modified_by=excluded.last_modified_by",params![m.id,m.space_id,m.name,m.sort_order,m.created_at,m.updated_at,m.deleted_at,m.version,m.sync_status,m.last_modified_by]).map_err(|e|e.to_string())?; }
 for t in &data.tasks { tx.execute("INSERT INTO tasks(id,title,description,status,priority,note_color,owner_id,owner_name,start_date,due_date,sort_order,space_id,space_module_id,cycle_id,parent_task_id,step_order,created_at,updated_at,deleted_at,purged_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,?19,?20,?21,?22,?23) ON CONFLICT(id) DO UPDATE SET title=excluded.title,description=excluded.description,status=excluded.status,priority=excluded.priority,note_color=excluded.note_color,owner_id=excluded.owner_id,owner_name=excluded.owner_name,start_date=excluded.start_date,due_date=excluded.due_date,sort_order=excluded.sort_order,space_id=excluded.space_id,space_module_id=excluded.space_module_id,cycle_id=excluded.cycle_id,parent_task_id=excluded.parent_task_id,step_order=excluded.step_order,updated_at=excluded.updated_at,deleted_at=excluded.deleted_at,purged_at=excluded.purged_at,version=excluded.version,sync_status=excluded.sync_status,last_modified_by=excluded.last_modified_by",params![t.id,t.title,t.note,t.status,t.priority,t.note_color,t.owner_id,t.owner,t.start,t.end,t.order,t.space_id,t.space_module_id,t.cycle_id,t.parent_task_id,t.step_order,t.created_at,t.updated_at,t.deleted_at,t.purged_at,t.version,t.sync_status,t.last_modified_by]).map_err(|e|e.to_string())?; }
 for cy in &data.cycles { tx.execute("INSERT INTO cycles(id,space_id,type,start_date,end_date,created_at,updated_at) VALUES(?1,?2,?3,?4,?5,?6,?7) ON CONFLICT(id) DO UPDATE SET space_id=excluded.space_id,type=excluded.type,start_date=excluded.start_date,end_date=excluded.end_date,updated_at=excluded.updated_at",params![cy.id,cy.space_id,cy.cycle_type,cy.start_date,cy.end_date,cy.created_at,cy.updated_at]).map_err(|e|e.to_string())?; }
 delete_absent(&tx, "tasks", data.tasks.iter().map(|t|t.id.as_str()).collect())?; delete_absent(&tx, "space_modules", data.space_modules.iter().map(|m|m.id.as_str()).collect())?; delete_absent(&tx, "spaces", data.spaces.iter().map(|s|s.id.as_str()).collect())?; delete_absent(&tx, "cycles", data.cycles.iter().map(|c|c.id.as_str()).collect())?; tx.commit().map_err(|e|e.to_string())?; let persisted=query_tasks(&c)?; if persisted.len()!=data.tasks.len(){return Err("v2 task write verification count mismatch".into())}; for t in &data.tasks { if !persisted.iter().any(|p|p.id==t.id){return Err(format!("v2 write verification failed: {}",t.id))} }; Ok(()) }
}
fn ensure_column(c:&Connection, table:&str, column:&str, definition:&str)->Result<(),String>{
 let mut statement=c.prepare(&format!("PRAGMA table_info({table})")).map_err(|e|e.to_string())?;
 let names=statement.query_map([],|row|row.get::<_,String>(1)).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string())?;
 if !names.iter().any(|name|name==column) {
  c.execute(&format!("ALTER TABLE {table} ADD COLUMN {column} {definition}"),[]).map_err(|e|e.to_string())?;
 }
 Ok(())
}
fn delete_absent(tx:&Transaction<'_>,table:&str,keep:HashSet<&str>)->Result<(),String>{ let mut statement=tx.prepare(&format!("SELECT id FROM {table}")).map_err(|e|e.to_string())?; let ids=statement.query_map([],|row|row.get::<_,String>(0)).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string())?; drop(statement); for id in ids { if !keep.contains(id.as_str()){tx.execute(&format!("DELETE FROM {table} WHERE id=?1"),params![id]).map_err(|e|e.to_string())?;} } Ok(()) }
fn validate(d:&PlannerV2Data)->Result<(),String>{ for t in &d.tasks { if t.start>t.end{return Err(format!("invalid date range: {}",t.id))}; if let Some(mid)=&t.space_module_id { let m=d.space_modules.iter().find(|m|&m.id==mid&&m.deleted_at.is_none()).ok_or_else(||format!("missing branch: {}",t.id))?; if t.space_id.as_deref()!=Some(&m.space_id){return Err(format!("branch outside space: {}",t.id))} }; if let Some(pid)=&t.parent_task_id { let parent=d.tasks.iter().find(|p|&p.id==pid).ok_or_else(||format!("missing parent: {}",t.id))?; if parent.parent_task_id.is_some(){return Err(format!("nested step: {}",t.id))}; if parent.space_id!=t.space_id||parent.space_module_id!=t.space_module_id{return Err(format!("step must inherit parent space/branch: {}",t.id))} } } Ok(()) }
fn query_spaces(c:&Connection)->Result<Vec<Space>,String>{
 let mut s=c.prepare("SELECT id,name,description,color,icon,created_at,updated_at,deleted_at,version,sync_status,last_modified_by FROM spaces ORDER BY name").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(Space{id:r.get(0)?,name:r.get(1)?,description:r.get(2)?,color:r.get(3)?,icon:r.get(4)?,created_at:r.get(5)?,updated_at:r.get(6)?,deleted_at:r.get(7)?,version:r.get(8)?,sync_status:r.get(9)?,last_modified_by:r.get(10)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}

impl V2Database {
 /// Today-focus placements follow the same soft-delete semantics as the
 /// macOS client and the shared server (deleted_at tombstone, client-side id),
 /// so the daily focus can be synced across devices.
 pub fn load_daily_focus(&self,date:&str)->Result<Vec<String>,String>{ let c=self.conn.lock().map_err(|e|e.to_string())?; let mut s=c.prepare("SELECT task_id FROM daily_task_placements WHERE date=?1 AND deleted_at IS NULL ORDER BY sort_order").map_err(|e|e.to_string())?; let ids=s.query_map(params![date],|r|r.get(0)).map_err(|e|e.to_string())?.collect::<Result<Vec<String>,_>>().map_err(|e|e.to_string())?; Ok(ids) }
 pub fn load_daily_focus_all(&self)->Result<Vec<DailyPlacementRowV2>,String>{ let c=self.conn.lock().map_err(|e|e.to_string())?; let mut s=c.prepare("SELECT id,date,task_id,sort_order,created_at,updated_at,deleted_at FROM daily_task_placements ORDER BY date ASC, sort_order ASC").map_err(|e|e.to_string())?; let rows=s.query_map([],|r|Ok(DailyPlacementRowV2{id:r.get(0)?,date:r.get(1)?,task_id:r.get(2)?,sort_order:r.get(3)?,created_at:r.get(4)?,updated_at:r.get(5)?,deleted_at:r.get(6)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string())?; Ok(rows) }
 /// Soft-delete semantics: existing placements for the date are tombstoned,
 /// then the given task ids are upserted in order (client-generated uuid ids,
 /// matching the macOS daily_task_placements contract).
 pub fn save_daily_focus(&self,date:&str,task_ids:&[String])->Result<(),String>{ let mut c=self.conn.lock().map_err(|e|e.to_string())?; let tx=c.transaction().map_err(|e|e.to_string())?; let now=chrono::Utc::now().to_rfc3339(); tx.execute("UPDATE daily_task_placements SET deleted_at=?1, updated_at=?1 WHERE date=?2 AND deleted_at IS NULL",params![now,date]).map_err(|e|e.to_string())?; for (index,task_id) in task_ids.iter().enumerate(){ let existing: Option<String>=tx.query_row("SELECT id FROM daily_task_placements WHERE date=?1 AND task_id=?2",params![date,task_id],|r|r.get(0)).optional().map_err(|e|e.to_string())?; if let Some(id)=existing { tx.execute("UPDATE daily_task_placements SET deleted_at=NULL, sort_order=?1, updated_at=?2 WHERE id=?3",params![(index as i64+1)*10,now,id]).map_err(|e|e.to_string())?; } else { let id=uuid::Uuid::new_v4().to_string(); tx.execute("INSERT INTO daily_task_placements(id,date,task_id,sort_order,created_at,updated_at) VALUES(?1,?2,?3,?4,?5,?5)",params![id,date,task_id,(index as i64+1)*10,now]).map_err(|e|e.to_string())?; } } tx.commit().map_err(|e|e.to_string())?; Ok(()) }
 pub fn replace_daily_focus_from_sync(&self,rows:&[DailyPlacementRowV2])->Result<(),String>{ let mut c=self.conn.lock().map_err(|e|e.to_string())?; let tx=c.transaction().map_err(|e|e.to_string())?; tx.execute("DELETE FROM daily_task_placements",[]).map_err(|e|e.to_string())?; for row in rows { tx.execute("INSERT INTO daily_task_placements(id,date,task_id,sort_order,created_at,updated_at,deleted_at) VALUES(?1,?2,?3,?4,?5,?6,?7)",params![row.id,row.date,row.task_id,row.sort_order,row.created_at,row.updated_at,row.deleted_at]).map_err(|e|e.to_string())?; } tx.commit().map_err(|e|e.to_string())?; Ok(()) }
 /// VACUUM INTO a consistent snapshot of the v2 database.
 pub fn backup_to(&self, backup_path: &std::path::Path) -> Result<(), String> {
  let conn = self.conn.lock().map_err(|e| e.to_string())?;
  conn.execute_batch(&format!("VACUUM INTO '{}'", backup_path.to_string_lossy())).map_err(|e| format!("v2 backup failed: {e}"))?;
  Ok(())
 }
 /// Local task → work folder mapping (task_folder_links, excluded from sync).
 pub fn get_folder_link(&self, task_id: &str) -> Result<Option<String>, String> {
  let c = self.conn.lock().map_err(|e| e.to_string())?;
  let row: Option<String> = c.query_row("SELECT folder_path FROM task_folder_links WHERE task_id=?1", params![task_id], |r| r.get(0)).optional().map_err(|e| e.to_string())?;
  Ok(row)
 }
 pub fn set_folder_link(&self, task_id: &str, folder_path: &str) -> Result<(), String> {
  let now = chrono::Utc::now().to_rfc3339();
  let c = self.conn.lock().map_err(|e| e.to_string())?;
  c.execute("INSERT INTO task_folder_links(task_id,folder_path,created_at,updated_at) VALUES(?1,?2,?3,?3) ON CONFLICT(task_id) DO UPDATE SET folder_path=excluded.folder_path, updated_at=excluded.updated_at", params![task_id, folder_path, now]).map_err(|e| e.to_string())?;
  Ok(())
 }
 pub fn remove_folder_link(&self, task_id: &str) -> Result<(), String> {
  let c = self.conn.lock().map_err(|e| e.to_string())?;
  c.execute("DELETE FROM task_folder_links WHERE task_id=?1", params![task_id]).map_err(|e| e.to_string())?;
  Ok(())
 }
 /// Validate first, snapshot the live DB, then restore with SQLite's atomic backup API.
 pub fn restore_from(&self, backup_path: &std::path::Path) -> Result<(), String> {
  let source = Connection::open_with_flags(backup_path, rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY).map_err(|e| format!("备份不可读取: {e}"))?;
  let integrity: String = source.query_row("PRAGMA quick_check", [], |r| r.get(0)).map_err(|e| format!("备份校验失败: {e}"))?;
  if integrity != "ok" { return Err("备份数据库校验未通过".into()); }
  // Reject legacy or foreign databases before touching the current connection.
  query_tasks(&source)?;
  query_modules(&source)?;
  query_cycles(&source)?;
  for table in ["spaces", "daily_task_placements", "task_folder_links"] {
   source.prepare(&format!("SELECT * FROM {table} LIMIT 0")).map_err(|e| format!("备份缺少数据表: {e}"))?;
  }
  let dir = v2_path()?.parent().ok_or("数据库目录无效")?.join("backups");
  std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
  let safety = dir.join(format!("seqra-v2-before-restore-{}.sqlite", uuid::Uuid::new_v4()));
  let mut live = self.conn.lock().map_err(|e| e.to_string())?;
  live.backup(rusqlite::DatabaseName::Main, &safety, None).map_err(|e| format!("恢复前安全备份失败: {e}"))?;
  let restore = rusqlite::backup::Backup::new(&source, &mut live).map_err(|e| format!("恢复初始化失败: {e}"))?;
  match restore.step(-1).map_err(|e| format!("恢复失败: {e}"))? {
   rusqlite::backup::StepResult::Done => Ok(()),
   _ => Err("数据库正忙，请稍后重试；当前数据保持不变".into()),
  }
 }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DailyPlacementRowV2 { pub id: String, pub date: String, pub task_id: String, pub sort_order: i64, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String> }

fn query_modules(c:&Connection)->Result<Vec<SpaceModule>,String>{
 let mut s=c.prepare("SELECT id,space_id,name,sort_order,created_at,updated_at,deleted_at,version,sync_status,last_modified_by FROM space_modules ORDER BY sort_order").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(SpaceModule{id:r.get(0)?,space_id:r.get(1)?,name:r.get(2)?,sort_order:r.get(3)?,created_at:r.get(4)?,updated_at:r.get(5)?,deleted_at:r.get(6)?,version:r.get(7)?,sync_status:r.get(8)?,last_modified_by:r.get(9)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}
fn query_tasks(c:&Connection)->Result<Vec<Task>,String>{
 let mut s=c.prepare("SELECT id,title,description,status,priority,note_color,owner_id,owner_name,start_date,due_date,sort_order,space_id,space_module_id,cycle_id,parent_task_id,step_order,created_at,updated_at,deleted_at,purged_at,version,sync_status,last_modified_by FROM tasks ORDER BY sort_order,created_at").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(Task{id:r.get(0)?,title:r.get(1)?,note:r.get(2)?,status:r.get(3)?,priority:r.get(4)?,note_color:r.get(5)?,owner_id:r.get(6)?,owner:r.get(7)?,start:r.get(8)?,end:r.get(9)?,order:r.get(10)?,space_id:r.get(11)?,space_module_id:r.get(12)?,cycle_id:r.get(13)?,parent_task_id:r.get(14)?,step_order:r.get(15)?,created_at:r.get(16)?,updated_at:r.get(17)?,deleted_at:r.get(18)?,purged_at:r.get(19)?,version:r.get(20)?,sync_status:r.get(21)?,last_modified_by:r.get(22)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}
fn query_cycles(c:&Connection)->Result<Vec<Cycle>,String>{
 let mut s=c.prepare("SELECT id,space_id,type,start_date,end_date,created_at,updated_at FROM cycles ORDER BY start_date").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(Cycle{id:r.get(0)?,space_id:r.get(1)?,cycle_type:r.get(2)?,start_date:r.get(3)?,end_date:r.get(4)?,created_at:r.get(5)?,updated_at:r.get(6)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}
fn v2_path()->Result<PathBuf,String>{let base=std::env::var("APPDATA").map(PathBuf::from).map_err(|_|"APPDATA not set".to_string())?;Ok(base.join("Seqra").join("seqra-v2.sqlite"))}
