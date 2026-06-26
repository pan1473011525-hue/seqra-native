use serde::{Deserialize, Serialize};
use std::sync::Mutex;

mod db;
mod schema;

use db::{Database, TaskRow};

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

pub fn run() {
    let db = Database::open().expect("Failed to initialize SQLite database");

    let app_state = Mutex::new(AppState { db });

    tauri::Builder::default()
        .manage(app_state)
        .invoke_handler(tauri::generate_handler![load_planner_data, save_planner_data])
        .run(tauri::generate_context!())
        .expect("error while running Seqra Windows Tauri app");
}
