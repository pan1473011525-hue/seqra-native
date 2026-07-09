use serde::{Deserialize, Serialize};
use std::fs;
use std::sync::Mutex;

mod db;
mod schema;

use db::{BackupInfo, DailyPlacementRow, Database, TaskRow};

#[derive(Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
struct PlannerTask {
    id: String,
    title: String,
    module: String,
    owner: String,
    start: String,
    end: String,
    order: f64,
    priority: String,
    status: String,
    note_color: String,
    note: String,
    #[serde(default)]
    deleted_at: Option<String>,
}

#[derive(Serialize, Deserialize, Clone)]
struct PlannerData {
    tasks: Vec<PlannerTask>,
    modules: Vec<String>,
}

#[derive(Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
struct DailyTaskPlacement {
    id: String,
    task_id: String,
    date: String,
    sort_order: i64,
    created_at: String,
    updated_at: String,
    #[serde(default)]
    deleted_at: Option<String>,
}

impl From<TaskRow> for PlannerTask {
    fn from(row: TaskRow) -> Self {
        PlannerTask {
            id: row.id,
            title: row.title,
            module: row.module,
            owner: row.owner,
            start: row.start,
            end: row.end,
            order: row.order,
            priority: row.priority,
            status: row.status,
            note_color: row.note_color,
            note: row.note,
            deleted_at: row.deleted_at,
        }
    }
}

impl From<DailyPlacementRow> for DailyTaskPlacement {
    fn from(row: DailyPlacementRow) -> Self {
        DailyTaskPlacement {
            id: row.id,
            task_id: row.task_id,
            date: row.date,
            sort_order: row.sort_order,
            created_at: row.created_at,
            updated_at: row.updated_at,
            deleted_at: row.deleted_at,
        }
    }
}

impl From<&PlannerTask> for TaskRow {
    fn from(task: &PlannerTask) -> Self {
        TaskRow {
            id: task.id.clone(),
            title: task.title.clone(),
            note: task.note.clone(),
            module: task.module.clone(),
            status: task.status.clone(),
            priority: task.priority.clone(),
            note_color: task.note_color.clone(),
            owner: task.owner.clone(),
            start: task.start.clone(),
            end: task.end.clone(),
            order: task.order,
            deleted_at: task.deleted_at.clone(),
        }
    }
}

struct AppState {
    db: Database,
}

#[tauri::command]
fn load_planner_data(state: tauri::State<'_, Mutex<AppState>>) -> Result<PlannerData, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let tasks: Vec<PlannerTask> = state
        .db
        .load_tasks()?
        .into_iter()
        .map(PlannerTask::from)
        .collect();
    let modules = state.db.load_modules()?;
    Ok(PlannerData { tasks, modules })
}

#[tauri::command]
fn save_planner_data(
    state: tauri::State<'_, Mutex<AppState>>,
    data: PlannerData,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let rows: Vec<TaskRow> = data.tasks.iter().map(TaskRow::from).collect();
    state.db.save_tasks(&rows)?;
    state.db.save_modules(&data.modules)?;
    Ok(())
}

#[tauri::command]
fn export_planner_json(state: tauri::State<'_, Mutex<AppState>>) -> Result<String, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let tasks: Vec<PlannerTask> = state
        .db
        .load_tasks()?
        .into_iter()
        .map(PlannerTask::from)
        .collect();
    let modules = state.db.load_modules()?;
    let data = PlannerData { tasks, modules };
    serde_json::to_string_pretty(&data).map_err(|e| format!("Serialization failed: {}", e))
}

#[tauri::command]
fn import_planner_json(
    state: tauri::State<'_, Mutex<AppState>>,
    json: String,
) -> Result<(), String> {
    let data: PlannerData =
        serde_json::from_str(&json).map_err(|e| format!("Invalid JSON: {}", e))?;
    if data.modules.is_empty() {
        return Err("JSON must contain a modules array".into());
    }
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let rows: Vec<TaskRow> = data.tasks.iter().map(TaskRow::from).collect();
    state.db.save_tasks(&rows)?;
    state.db.save_modules(&data.modules)?;
    Ok(())
}

#[tauri::command]
fn create_manual_backup(state: tauri::State<'_, Mutex<AppState>>) -> Result<BackupInfo, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state.db.create_manual_backup()
}

#[tauri::command]
fn list_backups(state: tauri::State<'_, Mutex<AppState>>) -> Result<Vec<BackupInfo>, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state.db.list_backups()
}

#[tauri::command]
fn restore_sqlite_backup(
    state: tauri::State<'_, Mutex<AppState>>,
    backup_path: String,
) -> Result<BackupInfo, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state.db.restore_sqlite_backup(&backup_path)
}

#[tauri::command]
fn load_daily_placements(
    state: tauri::State<'_, Mutex<AppState>>,
    date: String,
) -> Result<Vec<DailyTaskPlacement>, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let placements = state
        .db
        .load_daily_placements(&date)?
        .into_iter()
        .map(DailyTaskPlacement::from)
        .collect();
    Ok(placements)
}

#[tauri::command]
fn add_daily_placement(
    state: tauri::State<'_, Mutex<AppState>>,
    date: String,
    task_id: String,
) -> Result<DailyTaskPlacement, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state
        .db
        .add_daily_placement(&date, &task_id)
        .map(DailyTaskPlacement::from)
}

#[tauri::command]
fn remove_daily_placement(
    state: tauri::State<'_, Mutex<AppState>>,
    date: String,
    task_id: String,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state.db.remove_daily_placement(&date, &task_id)
}

#[tauri::command]
fn reorder_daily_placements(
    state: tauri::State<'_, Mutex<AppState>>,
    date: String,
    ordered_task_ids: Vec<String>,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state.db.reorder_daily_placements(&date, &ordered_task_ids)
}

pub fn run() {
    let db = Database::open().expect("Failed to initialize SQLite database");

    let app_state = Mutex::new(AppState { db });

    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .manage(app_state)
        .invoke_handler(tauri::generate_handler![
            load_planner_data,
            save_planner_data,
            export_planner_json,
            import_planner_json,
            create_manual_backup,
            list_backups,
            restore_sqlite_backup,
            load_daily_placements,
            add_daily_placement,
            remove_daily_placement,
            reorder_daily_placements,
            export_planner_json_to_file,
            import_planner_json_from_file
        ])
        .run(tauri::generate_context!())
        .expect("error while running Seqra Windows Tauri app");
}

// ── File-based export / import (for native dialog flow) ──

#[tauri::command]
fn export_planner_json_to_file(
    state: tauri::State<'_, Mutex<AppState>>,
    path: String,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let tasks: Vec<PlannerTask> = state
        .db
        .load_tasks()?
        .into_iter()
        .map(PlannerTask::from)
        .collect();
    let modules = state.db.load_modules()?;
    let data = PlannerData { tasks, modules };
    let json = serde_json::to_string_pretty(&data)
        .map_err(|e| format!("Serialization failed: {}", e))?;
    fs::write(&path, json).map_err(|e| format!("Failed to write file: {}", e))?;
    Ok(())
}

#[tauri::command]
fn import_planner_json_from_file(
    state: tauri::State<'_, Mutex<AppState>>,
    path: String,
) -> Result<(), String> {
    let json = fs::read_to_string(&path)
        .map_err(|e| format!("Failed to read file: {}", e))?;
    let data: PlannerData =
        serde_json::from_str(&json).map_err(|e| format!("Invalid JSON: {}", e))?;
    if data.modules.is_empty() {
        return Err("JSON must contain a modules array".into());
    }
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let rows: Vec<TaskRow> = data.tasks.iter().map(TaskRow::from).collect();
    state.db.save_tasks(&rows)?;
    state.db.save_modules(&data.modules)?;
    Ok(())
}
