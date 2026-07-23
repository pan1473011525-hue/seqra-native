//! Seqra 2.0 storage boundary. Kept separate from the legacy planner store so
//! the React shell can be migrated screen-by-screen without ever translating
//! 2.0 records back into the former flat-module schema.
use rusqlite::{params, Connection, Transaction};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::path::PathBuf;
use std::sync::Mutex;

const SCHEMA: &str = r#"
PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS spaces (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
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
 owner_name TEXT NOT NULL DEFAULT '我', start_date TEXT NOT NULL, due_date TEXT NOT NULL,
 sort_order REAL NOT NULL DEFAULT 0, space_id TEXT, space_module_id TEXT, cycle_id TEXT,
 parent_task_id TEXT, step_order REAL NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, purged_at TEXT,
 version INTEGER NOT NULL DEFAULT 1, sync_status TEXT NOT NULL DEFAULT 'synced', last_modified_by TEXT NOT NULL DEFAULT 'windows',
 FOREIGN KEY(space_id) REFERENCES spaces(id), FOREIGN KEY(space_module_id) REFERENCES space_modules(id)
);
CREATE TABLE IF NOT EXISTS daily_task_placements (
 id TEXT PRIMARY KEY, date TEXT NOT NULL, task_id TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT,
 UNIQUE(date, task_id)
);
CREATE INDEX IF NOT EXISTS idx_v2_tasks_dates ON tasks(start_date, due_date);
CREATE INDEX IF NOT EXISTS idx_v2_tasks_space ON tasks(space_id, space_module_id, deleted_at);
CREATE INDEX IF NOT EXISTS idx_v2_tasks_parent ON tasks(parent_task_id, step_order, deleted_at);
"#;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Space { pub id: String, pub name: String, #[serde(default)] pub description: String, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String>, #[serde(default)] pub version: i64, #[serde(default)] pub sync_status: String, #[serde(default)] pub last_modified_by: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SpaceModule { pub id: String, pub space_id: String, pub name: String, #[serde(default)] pub sort_order: f64, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String>, #[serde(default)] pub version: i64, #[serde(default)] pub sync_status: String, #[serde(default)] pub last_modified_by: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Task { pub id: String, pub title: String, #[serde(default)] pub note: String, pub status: String, pub priority: String, pub note_color: String, #[serde(default)] pub owner: String, pub start: String, pub end: String, #[serde(default)] pub order: f64, #[serde(default)] pub space_id: Option<String>, #[serde(default)] pub space_module_id: Option<String>, #[serde(default)] pub cycle_id: Option<String>, #[serde(default)] pub parent_task_id: Option<String>, #[serde(default)] pub step_order: f64, pub created_at: String, pub updated_at: String, #[serde(default)] pub deleted_at: Option<String>, #[serde(default)] pub purged_at: Option<String>, #[serde(default)] pub version: i64, #[serde(default)] pub sync_status: String, #[serde(default)] pub last_modified_by: String }
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlannerV2Data { pub tasks: Vec<Task>, pub spaces: Vec<Space>, pub space_modules: Vec<SpaceModule> }

pub struct V2Database { conn: Mutex<Connection> }
impl V2Database {
 pub fn open() -> Result<Self,String> { let path = v2_path()?; if let Some(p)=path.parent(){std::fs::create_dir_all(p).map_err(|e|e.to_string())?}; let c=Connection::open(path).map_err(|e|e.to_string())?; c.execute_batch(SCHEMA).map_err(|e|format!("init v2 schema: {e}"))?; ensure_column(&c, "spaces", "sync_status", "TEXT NOT NULL DEFAULT 'synced'")?; ensure_column(&c, "space_modules", "sync_status", "TEXT NOT NULL DEFAULT 'synced'")?; ensure_column(&c, "tasks", "purged_at", "TEXT")?; Ok(Self{conn:Mutex::new(c)}) }
 pub fn load(&self)->Result<PlannerV2Data,String>{ let c=self.conn.lock().map_err(|e|e.to_string())?; Ok(PlannerV2Data{ spaces: query_spaces(&c)?, space_modules:query_modules(&c)?, tasks:query_tasks(&c)? }) }
 pub fn save(&self,data:&PlannerV2Data)->Result<(),String>{ validate(data)?; let mut c=self.conn.lock().map_err(|e|e.to_string())?; let tx=c.transaction().map_err(|e|e.to_string())?; for s in &data.spaces { tx.execute("INSERT INTO spaces(id,name,description,created_at,updated_at,deleted_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9) ON CONFLICT(id) DO UPDATE SET name=excluded.name,description=excluded.description,updated_at=excluded.updated_at,deleted_at=excluded.deleted_at,version=excluded.version,sync_status=excluded.sync_status,last_modified_by=excluded.last_modified_by",params![s.id,s.name,s.description,s.created_at,s.updated_at,s.deleted_at,s.version,s.sync_status,s.last_modified_by]).map_err(|e|e.to_string())?; }
 for m in &data.space_modules { tx.execute("INSERT INTO space_modules(id,space_id,name,sort_order,created_at,updated_at,deleted_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10) ON CONFLICT(id) DO UPDATE SET space_id=excluded.space_id,name=excluded.name,sort_order=excluded.sort_order,updated_at=excluded.updated_at,deleted_at=excluded.deleted_at,version=excluded.version,sync_status=excluded.sync_status,last_modified_by=excluded.last_modified_by",params![m.id,m.space_id,m.name,m.sort_order,m.created_at,m.updated_at,m.deleted_at,m.version,m.sync_status,m.last_modified_by]).map_err(|e|e.to_string())?; }
 for t in &data.tasks { tx.execute("INSERT INTO tasks(id,title,description,status,priority,note_color,owner_name,start_date,due_date,sort_order,space_id,space_module_id,cycle_id,parent_task_id,step_order,created_at,updated_at,deleted_at,purged_at,version,sync_status,last_modified_by) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,?19,?20,?21,?22) ON CONFLICT(id) DO UPDATE SET title=excluded.title,description=excluded.description,status=excluded.status,priority=excluded.priority,note_color=excluded.note_color,owner_name=excluded.owner_name,start_date=excluded.start_date,due_date=excluded.due_date,sort_order=excluded.sort_order,space_id=excluded.space_id,space_module_id=excluded.space_module_id,cycle_id=excluded.cycle_id,parent_task_id=excluded.parent_task_id,step_order=excluded.step_order,updated_at=excluded.updated_at,deleted_at=excluded.deleted_at,purged_at=excluded.purged_at,version=excluded.version,sync_status=excluded.sync_status,last_modified_by=excluded.last_modified_by",params![t.id,t.title,t.note,t.status,t.priority,t.note_color,t.owner,t.start,t.end,t.order,t.space_id,t.space_module_id,t.cycle_id,t.parent_task_id,t.step_order,t.created_at,t.updated_at,t.deleted_at,t.purged_at,t.version,t.sync_status,t.last_modified_by]).map_err(|e|e.to_string())?; }
 delete_absent(&tx, "tasks", data.tasks.iter().map(|t|t.id.as_str()).collect())?; delete_absent(&tx, "space_modules", data.space_modules.iter().map(|m|m.id.as_str()).collect())?; delete_absent(&tx, "spaces", data.spaces.iter().map(|s|s.id.as_str()).collect())?; tx.commit().map_err(|e|e.to_string())?; let persisted=query_tasks(&c)?; if persisted.len()!=data.tasks.len(){return Err("v2 task write verification count mismatch".into())}; for t in &data.tasks { if !persisted.iter().any(|p|p.id==t.id){return Err(format!("v2 write verification failed: {}",t.id))} }; Ok(()) }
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
 let mut s=c.prepare("SELECT id,name,description,created_at,updated_at,deleted_at,version,sync_status,last_modified_by FROM spaces ORDER BY name").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(Space{id:r.get(0)?,name:r.get(1)?,description:r.get(2)?,created_at:r.get(3)?,updated_at:r.get(4)?,deleted_at:r.get(5)?,version:r.get(6)?,sync_status:r.get(7)?,last_modified_by:r.get(8)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}

impl V2Database {
 /// Today-focus placements are local-only (same as macOS daily_task_placements).
 pub fn load_daily_focus(&self,date:&str)->Result<Vec<String>,String>{ let c=self.conn.lock().map_err(|e|e.to_string())?; let mut s=c.prepare("SELECT task_id FROM daily_task_placements WHERE date=?1 AND deleted_at IS NULL ORDER BY sort_order").map_err(|e|e.to_string())?; let ids=s.query_map(params![date],|r|r.get(0)).map_err(|e|e.to_string())?.collect::<Result<Vec<String>,_>>().map_err(|e|e.to_string())?; Ok(ids) }
 pub fn save_daily_focus(&self,date:&str,task_ids:&[String])->Result<(),String>{ let mut c=self.conn.lock().map_err(|e|e.to_string())?; let tx=c.transaction().map_err(|e|e.to_string())?; tx.execute("DELETE FROM daily_task_placements WHERE date=?1",params![date]).map_err(|e|e.to_string())?; let now=chrono::Utc::now().to_rfc3339(); for (index,task_id) in task_ids.iter().enumerate(){ let id=format!("{}:{}",date,task_id); tx.execute("INSERT INTO daily_task_placements(id,date,task_id,sort_order,created_at,updated_at) VALUES(?1,?2,?3,?4,?5,?5)",params![id,date,task_id,(index as i64+1)*10,now]).map_err(|e|e.to_string())?; } tx.commit().map_err(|e|e.to_string())?; Ok(()) }
}
fn query_modules(c:&Connection)->Result<Vec<SpaceModule>,String>{
 let mut s=c.prepare("SELECT id,space_id,name,sort_order,created_at,updated_at,deleted_at,version,sync_status,last_modified_by FROM space_modules ORDER BY sort_order").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(SpaceModule{id:r.get(0)?,space_id:r.get(1)?,name:r.get(2)?,sort_order:r.get(3)?,created_at:r.get(4)?,updated_at:r.get(5)?,deleted_at:r.get(6)?,version:r.get(7)?,sync_status:r.get(8)?,last_modified_by:r.get(9)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}
fn query_tasks(c:&Connection)->Result<Vec<Task>,String>{
 let mut s=c.prepare("SELECT id,title,description,status,priority,note_color,owner_name,start_date,due_date,sort_order,space_id,space_module_id,cycle_id,parent_task_id,step_order,created_at,updated_at,deleted_at,purged_at,version,sync_status,last_modified_by FROM tasks ORDER BY sort_order,created_at").map_err(|e|e.to_string())?;
 let result=s.query_map([],|r|Ok(Task{id:r.get(0)?,title:r.get(1)?,note:r.get(2)?,status:r.get(3)?,priority:r.get(4)?,note_color:r.get(5)?,owner:r.get(6)?,start:r.get(7)?,end:r.get(8)?,order:r.get(9)?,space_id:r.get(10)?,space_module_id:r.get(11)?,cycle_id:r.get(12)?,parent_task_id:r.get(13)?,step_order:r.get(14)?,created_at:r.get(15)?,updated_at:r.get(16)?,deleted_at:r.get(17)?,purged_at:r.get(18)?,version:r.get(19)?,sync_status:r.get(20)?,last_modified_by:r.get(21)?})).map_err(|e|e.to_string())?.collect::<Result<Vec<_>,_>>().map_err(|e|e.to_string());
 result
}
fn v2_path()->Result<PathBuf,String>{let base=std::env::var("APPDATA").map(PathBuf::from).map_err(|_|"APPDATA not set".to_string())?;Ok(base.join("Seqra").join("seqra-v2.sqlite"))}
