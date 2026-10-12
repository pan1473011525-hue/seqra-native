use serde::{Deserialize, Serialize};
use std::fs;
use std::io::Read;
use std::os::windows::process::CommandExt;
use std::process::{Child, Command, Stdio};
use std::sync::Mutex;
use std::time::Duration;
use tauri::Manager;

mod db;
mod identity;
mod local_network;
mod schema;
mod v2_store;

use db::{BackupInfo, CanvasItemRow, DailyPlacementRow, Database, ModuleRow, TaskRow};
use identity::DeviceIdentity;
use v2_store::{PlannerV2Data, V2Database};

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
    #[serde(default)]
    created_at: Option<String>,
    #[serde(default)]
    updated_at: Option<String>,
    #[serde(default)]
    version: Option<i64>,
    #[serde(default)]
    sync_status: Option<String>,
    #[serde(default)]
    last_modified_by: Option<String>,
}

#[derive(Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
struct PlannerData {
    tasks: Vec<PlannerTask>,
    modules: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    module_records: Vec<PlannerModule>,
}

#[derive(Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
struct PlannerModule {
    id: String,
    name: String,
    sort_order: f64,
    #[serde(default)]
    created_at: Option<String>,
    #[serde(default)]
    updated_at: Option<String>,
    #[serde(default)]
    deleted_at: Option<String>,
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

#[derive(Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
struct CanvasItem {
    id: String,
    task_id: String,
    item_type: String,
    #[serde(default)]
    text_content: Option<String>,
    #[serde(default)]
    image_path: Option<String>,
    x: f64,
    y: f64,
    width: f64,
    height: f64,
    z_index: i64,
    rotation: f64,
    text_font_size: f64,
    text_color: String,
    text_bold: bool,
    text_italic: bool,
    text_alignment: String,
    #[serde(default)]
    group_id: Option<String>,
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
            created_at: row.created_at,
            updated_at: row.updated_at,
            version: row.version,
            sync_status: row.sync_status,
            last_modified_by: row.last_modified_by,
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

impl From<ModuleRow> for PlannerModule {
    fn from(row: ModuleRow) -> Self {
        PlannerModule {
            id: row.id,
            name: row.name,
            sort_order: row.sort_order,
            created_at: row.created_at,
            updated_at: row.updated_at,
            deleted_at: row.deleted_at,
        }
    }
}

impl From<&PlannerModule> for ModuleRow {
    fn from(module: &PlannerModule) -> Self {
        ModuleRow {
            id: module.id.clone(),
            name: module.name.clone(),
            sort_order: module.sort_order,
            created_at: module.created_at.clone(),
            updated_at: module.updated_at.clone(),
            deleted_at: module.deleted_at.clone(),
        }
    }
}

impl From<&DailyTaskPlacement> for DailyPlacementRow {
    fn from(placement: &DailyTaskPlacement) -> Self {
        DailyPlacementRow {
            id: placement.id.clone(),
            task_id: placement.task_id.clone(),
            date: placement.date.clone(),
            sort_order: placement.sort_order,
            created_at: placement.created_at.clone(),
            updated_at: placement.updated_at.clone(),
            deleted_at: placement.deleted_at.clone(),
        }
    }
}

impl From<CanvasItemRow> for CanvasItem {
    fn from(row: CanvasItemRow) -> Self {
        CanvasItem {
            id: row.id,
            task_id: row.task_id,
            item_type: row.item_type,
            text_content: row.text_content,
            image_path: row.image_path,
            x: row.x,
            y: row.y,
            width: row.width,
            height: row.height,
            z_index: row.z_index,
            rotation: row.rotation,
            text_font_size: row.text_font_size,
            text_color: row.text_color,
            text_bold: row.text_bold,
            text_italic: row.text_italic,
            text_alignment: row.text_alignment,
            group_id: row.group_id,
            created_at: row.created_at,
            updated_at: row.updated_at,
            deleted_at: row.deleted_at,
        }
    }
}

impl From<&CanvasItem> for CanvasItemRow {
    fn from(item: &CanvasItem) -> Self {
        CanvasItemRow {
            id: item.id.clone(),
            task_id: item.task_id.clone(),
            item_type: item.item_type.clone(),
            text_content: item.text_content.clone(),
            image_path: item.image_path.clone(),
            x: item.x,
            y: item.y,
            width: item.width,
            height: item.height,
            z_index: item.z_index,
            rotation: item.rotation,
            text_font_size: item.text_font_size,
            text_color: item.text_color.clone(),
            text_bold: item.text_bold,
            text_italic: item.text_italic,
            text_alignment: item.text_alignment.clone(),
            group_id: item.group_id.clone(),
            created_at: item.created_at.clone(),
            updated_at: item.updated_at.clone(),
            deleted_at: item.deleted_at.clone(),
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
            created_at: task.created_at.clone(),
            updated_at: task.updated_at.clone(),
            version: task.version,
            sync_status: task.sync_status.clone(),
            last_modified_by: task.last_modified_by.clone(),
        }
    }
}

struct AppState {
    db: Database,
}

struct V2State {
    db: V2Database,
}

/// Product-model command boundary for all new 2.0 screens. The legacy planner
/// commands intentionally remain separate until their React callers are gone.
#[tauri::command]
fn load_planner_v2_data(state: tauri::State<'_, Mutex<V2State>>) -> Result<PlannerV2Data, String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.load()
}

#[tauri::command]
fn save_planner_v2_data(
    state: tauri::State<'_, Mutex<V2State>>,
    data: PlannerV2Data,
) -> Result<(), String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.save(&data)
}

#[tauri::command]
fn load_daily_focus_v2(state: tauri::State<'_, Mutex<V2State>>, date: String) -> Result<Vec<String>, String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.load_daily_focus(&date)
}

#[tauri::command]
fn save_daily_focus_v2(state: tauri::State<'_, Mutex<V2State>>, date: String, task_ids: Vec<String>) -> Result<(), String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.save_daily_focus(&date, &task_ids)
}

#[tauri::command]
fn load_daily_focus_all_v2(state: tauri::State<'_, Mutex<V2State>>) -> Result<Vec<v2_store::DailyPlacementRowV2>, String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.load_daily_focus_all()
}

#[tauri::command]
fn replace_daily_focus_from_sync(state: tauri::State<'_, Mutex<V2State>>, rows: Vec<v2_store::DailyPlacementRowV2>) -> Result<(), String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.replace_daily_focus_from_sync(&rows)
}

// ── Task work-folder links (local only, mirrors macOS task_folder_links) ──

#[tauri::command]
fn get_task_folder_link(state: tauri::State<'_, Mutex<V2State>>, task_id: String) -> Result<Option<String>, String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.get_folder_link(&task_id)
}

#[tauri::command]
fn set_task_folder_link(state: tauri::State<'_, Mutex<V2State>>, task_id: String, folder_path: String) -> Result<(), String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.set_folder_link(&task_id, &folder_path)
}

#[tauri::command]
fn open_task_folder(state: tauri::State<'_, Mutex<V2State>>, task_id: String) -> Result<(), String> {
    let path = state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.get_folder_link(&task_id)?
        .ok_or_else(|| "尚未关联工作文件夹".to_string())?;
    let folder = std::path::Path::new(&path).canonicalize().map_err(|e| format!("文件夹不可访问: {e}"))?;
    if !folder.is_dir() { return Err("关联路径不是文件夹".into()); }
    Command::new("explorer.exe").arg(&folder).spawn().map_err(|e| format!("打开文件夹失败: {e}"))?;
    Ok(())
}

#[tauri::command]
fn remove_task_folder_link(state: tauri::State<'_, Mutex<V2State>>, task_id: String) -> Result<(), String> {
    state.lock().map_err(|e| format!("V2 state lock: {e}"))?.db.remove_folder_link(&task_id)
}

struct LanServerState {
    child: Mutex<Option<Child>>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct LanServerStatus {
    running: bool,
    port: u16,
    message: String,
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
    let module_records = state
        .db
        .load_module_records()?
        .into_iter()
        .map(PlannerModule::from)
        .collect();
    Ok(PlannerData { tasks, modules, module_records })
}

#[tauri::command]
fn save_planner_data(
    state: tauri::State<'_, Mutex<AppState>>,
    data: PlannerData,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let rows: Vec<TaskRow> = data.tasks.iter().map(TaskRow::from).collect();
    let module_rows: Vec<ModuleRow> = data.module_records.iter().map(ModuleRow::from).collect();
    state.db.save_tasks(&rows)?;
    state.db.save_module_records(&module_rows, &data.modules)?;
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
    let data = PlannerData { tasks, modules, module_records: Vec::new() };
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
    let module_rows: Vec<ModuleRow> = data.module_records.iter().map(ModuleRow::from).collect();
    state.db.save_tasks(&rows)?;
    state.db.save_module_records(&module_rows, &data.modules)?;
    Ok(())
}

#[tauri::command]
fn create_manual_backup(state: tauri::State<'_, Mutex<AppState>>, v2_state: tauri::State<'_, Mutex<V2State>>, retention: Option<usize>) -> Result<BackupInfo, String> {
    // Backup both databases: the legacy planner db and the Seqra 2.0 v2 db.
    let legacy = state.lock().map_err(|e| format!("State lock: {}", e))?.db.create_manual_backup()?;
    let timestamp = chrono::Local::now().format("%Y%m%d-%H%M%S").to_string();
    let v2_path = backups_dir()?.join(format!("seqra-v2-manual-{}.sqlite", timestamp));
    v2_state.lock().map_err(|e| format!("V2 state lock: {}", e))?.db.backup_to(&v2_path)?;
    prune_backup_dir("seqra-v2-manual-", retention.unwrap_or(14).clamp(1, 60))?;
    Ok(legacy)
}

/// Startup / manual trigger: one automatic backup per calendar day for both
/// databases, pruned by retention. Mirrors macOS createDailyBackupIfNeeded.
fn run_daily_backup_internal(app_state: &Mutex<AppState>, v2_state: &Mutex<V2State>, retention: usize) -> Result<BackupInfo, String> {
    let dir = backups_dir()?;
    std::fs::create_dir_all(&dir).map_err(|e| format!("Failed to create backup dir: {}", e))?;
    let today = chrono::Local::now().format("%Y%m%d").to_string();
    let has_auto = std::fs::read_dir(&dir).map_err(|e| format!("Failed to read backup dir: {}", e))?
        .flatten()
        .any(|entry| entry.file_name().to_string_lossy().starts_with(&format!("seqra-auto-{}", today)));
    if has_auto {
        return Err("今日已自动备份".into());
    }
    let timestamp = chrono::Local::now().format("%Y%m%d-%H%M%S").to_string();
    let legacy_path = dir.join(format!("seqra-auto-{}.sqlite", timestamp));
    let legacy = app_state.lock().map_err(|e| format!("State lock: {}", e))?.db.backup_to_path(&legacy_path)?;
    let v2_path = dir.join(format!("seqra-v2-auto-{}.sqlite", timestamp));
    v2_state.lock().map_err(|e| format!("V2 state lock: {}", e))?.db.backup_to(&v2_path)?;
    prune_backup_dir("seqra-auto-", retention.clamp(1, 60))?;
    prune_backup_dir("seqra-v2-auto-", retention.clamp(1, 60))?;
    Ok(legacy)
}

#[tauri::command]
fn run_daily_backup_if_needed(state: tauri::State<'_, Mutex<AppState>>, v2_state: tauri::State<'_, Mutex<V2State>>, retention: Option<usize>) -> Result<BackupInfo, String> {
    run_daily_backup_internal(&state, &v2_state, retention.unwrap_or(14))
}

#[tauri::command]
fn restore_v2_backup(v2_state: tauri::State<'_, Mutex<V2State>>, backup_path: String) -> Result<(), String> {
    let v2_state = v2_state.lock().map_err(|e| format!("V2 state lock: {}", e))?;
    v2_state.db.restore_from(std::path::Path::new(&backup_path))
}

fn backups_dir() -> Result<std::path::PathBuf, String> {
    let base = std::env::var("APPDATA").map(std::path::PathBuf::from).map_err(|_| "APPDATA not set".to_string())?;
    Ok(base.join("Seqra").join("backups"))
}

fn prune_backup_dir(prefix: &str, keep: usize) -> Result<(), String> {
    let dir = backups_dir()?;
    if !dir.exists() {
        return Ok(());
    }
    let mut files: Vec<std::path::PathBuf> = std::fs::read_dir(&dir).map_err(|e| format!("Failed to read backup dir: {}", e))?
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| {
            path.extension().map_or(false, |ext| ext == "sqlite")
                && path.file_name().and_then(|name| name.to_str()).map_or(false, |name| name.starts_with(prefix))
        })
        .collect();
    files.sort_by(|a, b| b.file_name().cmp(&a.file_name()));
    for file in files.iter().skip(keep) {
        let _ = std::fs::remove_file(file);
    }
    Ok(())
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

#[tauri::command]
fn replace_daily_placements_from_sync(
    state: tauri::State<'_, Mutex<AppState>>,
    placements: Vec<DailyTaskPlacement>,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let rows: Vec<DailyPlacementRow> = placements.iter().map(DailyPlacementRow::from).collect();
    state.db.replace_daily_placements_from_sync(&rows)
}

#[tauri::command]
fn upsert_daily_placements(
    state: tauri::State<'_, Mutex<AppState>>,
    placements: Vec<DailyTaskPlacement>,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let rows: Vec<DailyPlacementRow> = placements.iter().map(DailyPlacementRow::from).collect();
    state.db.upsert_daily_placements(&rows)
}

#[tauri::command]
fn load_task_canvas_items(
    state: tauri::State<'_, Mutex<AppState>>,
    task_id: String,
) -> Result<Vec<CanvasItem>, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let items = state
        .db
        .load_canvas_items(&task_id)?
        .into_iter()
        .map(CanvasItem::from)
        .collect();
    Ok(items)
}

#[tauri::command]
fn add_task_canvas_text_item(
    state: tauri::State<'_, Mutex<AppState>>,
    task_id: String,
    text_content: String,
    x: f64,
    y: f64,
) -> Result<CanvasItem, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state
        .db
        .add_canvas_text_item(&task_id, &text_content, x, y)
        .map(CanvasItem::from)
}

#[tauri::command]
fn add_task_canvas_image_item(
    state: tauri::State<'_, Mutex<AppState>>,
    task_id: String,
    image_path: String,
    x: f64,
    y: f64,
) -> Result<CanvasItem, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state
        .db
        .add_canvas_image_item(&task_id, &image_path, x, y)
        .map(CanvasItem::from)
}

#[tauri::command]
fn update_task_canvas_item(
    state: tauri::State<'_, Mutex<AppState>>,
    item: CanvasItem,
) -> Result<CanvasItem, String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    let row = CanvasItemRow::from(&item);
    state.db.update_canvas_item(&row).map(CanvasItem::from)
}

#[tauri::command]
fn remove_task_canvas_item(
    state: tauri::State<'_, Mutex<AppState>>,
    id: String,
) -> Result<(), String> {
    let state = state.lock().map_err(|e| format!("State lock: {}", e))?;
    state.db.remove_canvas_item(&id)
}

#[tauri::command]
fn import_canvas_image(source_path: String) -> Result<String, String> {
    let source = std::path::PathBuf::from(&source_path);
    if !source.is_file() {
        return Err("图片文件不存在".into());
    }

    let ext = source
        .extension()
        .and_then(|value| value.to_str())
        .unwrap_or("png")
        .to_lowercase();
    if !["png", "jpg", "jpeg", "webp"].contains(&ext.as_str()) {
        return Err("仅支持 png / jpg / jpeg / webp 图片".into());
    }

    let target_dir = db::canvas_assets_dir()?;
    fs::create_dir_all(&target_dir)
        .map_err(|e| format!("创建画布图片目录失败: {}", e))?;
    let target = target_dir.join(format!("{}.{}", uuid::Uuid::new_v4(), ext));
    fs::copy(&source, &target).map_err(|e| format!("复制画布图片失败: {}", e))?;
    Ok(target.to_string_lossy().to_string())
}

#[tauri::command]
fn discover_local_network(port: Option<u16>) -> Result<local_network::LocalNetworkInfo, String> {
    local_network::discover_local_network(port)
}

fn lan_server_paths(app: &tauri::AppHandle) -> Result<(std::path::PathBuf, std::path::PathBuf), String> {
    let resource_dir = app.path().resource_dir().map_err(|_| "未找到应用资源目录")?;
    eprintln!("[SeqraLAN] resource_dir: {}", resource_dir.display());
    // NSIS installs resolve `resource_dir()` to `<install>\\resources`, while
    // the portable executable resolves it to its own directory. Support both
    // distribution layouts without changing the LAN server itself.
    let installed_root = resource_dir.join("lan-server");
    let portable_root = resource_dir.join("resources").join("lan-server");
    let development_root = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("resources")
        .join("lan-server");
    let candidates = [installed_root, portable_root, development_root];

    for root in candidates {
        let node = root.join("node").join("node.exe");
        let server = root.join("server");
        let entry = server.join("src").join("index.js");
        eprintln!("[SeqraLAN] LAN server path: {}", root.display());
        eprintln!("[SeqraLAN] node.exe: {} exists={}", node.display(), node.is_file());
        eprintln!("[SeqraLAN] server entry: {} exists={}", entry.display(), entry.is_file());
        if node.is_file() && entry.is_file() {
            return Ok((node, server));
        }
    }

    Err(format!(
        "LAN server resources missing under {}",
        resource_dir.display()
    ))
}

fn server_status(state: &LanServerState) -> Result<LanServerStatus, String> {
    let mut child = state.child.lock().map_err(|e| format!("LAN 服务状态锁定失败: {}", e))?;
    let running = match child.as_mut() {
        Some(process) => process.try_wait().map_err(|e| format!("读取 LAN 服务状态失败: {}", e))?.is_none(),
        None => false,
    };
    if !running {
        *child = None;
    }
    Ok(LanServerStatus {
        running,
        port: 3100,
        message: if running { "局域网同步服务运行中".into() } else { "局域网同步服务未启动".into() },
    })
}

fn stop_lan_server_process(state: &LanServerState) -> Result<(), String> {
    let mut child = state.child.lock().map_err(|e| format!("LAN 服务状态锁定失败: {}", e))?;
    if let Some(mut process) = child.take() {
        process.kill().map_err(|_| "无法停止同步服务".to_string())?;
        let _ = process.wait();
    }
    Ok(())
}

#[tauri::command]
fn start_lan_server(app: tauri::AppHandle, state: tauri::State<'_, LanServerState>) -> Result<LanServerStatus, String> {
    eprintln!("[LAN] start requested");
    if server_status(&state)?.running {
        return server_status(&state);
    }
    let (node, server) = lan_server_paths(&app)?;
    let home = std::env::var("USERPROFILE").or_else(|_| std::env::var("HOME")).unwrap_or_default();
    eprintln!("[LAN] spawning node.exe");
    eprintln!("[LAN]   node path    : {}", node.display());
    eprintln!("[LAN]   working dir  : {}", server.display());
    eprintln!("[LAN]   argument     : src/index.js");
    eprintln!("[LAN]   PORT=3100 HOST=0.0.0.0");
    let mut child = Command::new(&node)
        .arg("src/index.js")
        .current_dir(&server)
        .env("PORT", "3100")
        .env("HOST", "0.0.0.0")
        .env("HOME", &home)
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .creation_flags(0x08000000)
        .spawn()
        .map_err(|e| format!("无法启动同步服务: {} (node={}, cwd={})", e, node.display(), server.display()))?;
    std::thread::sleep(Duration::from_millis(450));
    if let Some(status) = child
        .try_wait()
        .map_err(|e| format!("无法读取同步服务启动状态: {}", e))?
    {
        let mut detail = String::new();
        if let Some(mut stdout) = child.stdout.take() {
            let _ = stdout.read_to_string(&mut detail);
        }
        if let Some(mut stderr) = child.stderr.take() {
            let mut stderr_detail = String::new();
            let _ = stderr.read_to_string(&mut stderr_detail);
            if !stderr_detail.trim().is_empty() {
                if !detail.trim().is_empty() {
                    detail.push('\n');
                }
                detail.push_str(&stderr_detail);
            }
        }
        let detail = detail.trim();
        return Err(if detail.is_empty() {
            format!("同步服务启动后立即退出（{}）", status)
        } else {
            format!("同步服务启动后立即退出（{}）：{}", status, detail)
        });
    }
    if let Some(mut stdout) = child.stdout.take() {
        std::thread::spawn(move || {
            let mut detail = String::new();
            if stdout.read_to_string(&mut detail).is_ok() && !detail.trim().is_empty() {
                eprintln!("[SeqraLAN] node stdout: {}", detail.trim());
            }
        });
    }
    if let Some(mut stderr) = child.stderr.take() {
        std::thread::spawn(move || {
            let mut detail = String::new();
            if stderr.read_to_string(&mut detail).is_ok() && !detail.trim().is_empty() {
                eprintln!("[SeqraLAN] node stderr: {}", detail.trim());
            }
        });
    }
    eprintln!("[LAN] node.exe spawned, pid={}", child.id());
    let mut guard = state.child.lock().map_err(|e| format!("LAN 服务状态锁定失败: {}", e))?;
    *guard = Some(child);
    Ok(LanServerStatus { running: true, port: 3100, message: "局域网同步服务正在启动".into() })
}

#[tauri::command]
fn stop_lan_server(state: tauri::State<'_, LanServerState>) -> Result<LanServerStatus, String> {
    stop_lan_server_process(&state)?;
    Ok(LanServerStatus { running: false, port: 3100, message: "局域网同步服务已停止".into() })
}

#[tauri::command]
fn lan_server_status(state: tauri::State<'_, LanServerState>) -> Result<LanServerStatus, String> {
    server_status(&state)
}

// ── Device identity + request signing (server/src/security.js contract) ──

#[tauri::command]
fn get_or_create_device_identity() -> Result<DeviceIdentity, String> {
    identity::get_or_create_identity()
}

#[tauri::command]
fn sign_seqra_request(method: String, path: String, body: String) -> Result<identity::SeqraSignature, String> {
    identity::sign_request(&method, &path, &body)
}

pub fn run() {
    let db = Database::open().expect("Failed to initialize SQLite database");
    let v2_db = V2Database::open().expect("Failed to initialize Seqra 2.0 SQLite database");

    // One-shot legacy (1.x) → 2.0 migration when the v2 database is empty,
    // mirroring the macOS PlannerMigration startup behavior.
    let legacy_path = std::env::var("APPDATA")
        .map(std::path::PathBuf::from)
        .map(|p| p.join("Seqra").join("seqra.sqlite"))
        .unwrap_or_default();
    match v2_db.migrate_from_legacy(&legacy_path) {
        Ok(count) => eprintln!("[Migration] legacy → v2: {} tasks migrated", count),
        Err(message) => eprintln!("[Migration] legacy → v2 skipped: {}", message),
    }

    let app_state = Mutex::new(AppState { db });
    let v2_state = Mutex::new(V2State { db: v2_db });
    let lan_server_state = LanServerState { child: Mutex::new(None) };

    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .manage(app_state)
        .manage(v2_state)
        .manage(lan_server_state)
        .invoke_handler(tauri::generate_handler![
            load_planner_data,
            save_planner_data,
            load_planner_v2_data,
            save_planner_v2_data,
            load_daily_focus_v2,
            save_daily_focus_v2,
            load_daily_focus_all_v2,
            replace_daily_focus_from_sync,
            get_task_folder_link,
            open_task_folder,
            set_task_folder_link,
            remove_task_folder_link,
            export_planner_json,
            import_planner_json,
            create_manual_backup,
            list_backups,
            restore_sqlite_backup,
            restore_v2_backup,
            run_daily_backup_if_needed,
            load_daily_placements,
            add_daily_placement,
            remove_daily_placement,
            reorder_daily_placements,
            replace_daily_placements_from_sync,
            upsert_daily_placements,
            load_task_canvas_items,
            add_task_canvas_text_item,
            add_task_canvas_image_item,
            update_task_canvas_item,
            remove_task_canvas_item,
            import_canvas_image,
            discover_local_network,
            start_lan_server,
            stop_lan_server,
            lan_server_status,
            get_or_create_device_identity,
            sign_seqra_request,
            export_planner_json_to_file,
            import_planner_json_from_file
        ])
        .build(tauri::generate_context!())
        .expect("error while building Seqra Windows Tauri app")
        .run(|app_handle: &tauri::AppHandle, event| {
            if matches!(event, tauri::RunEvent::ExitRequested { .. } | tauri::RunEvent::Exit) {
                let state = app_handle.state::<LanServerState>();
                let _ = stop_lan_server_process(&state);
            }
        });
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
    let data = PlannerData { tasks, modules, module_records: Vec::new() };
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
    let module_rows: Vec<ModuleRow> = data.module_records.iter().map(ModuleRow::from).collect();
    state.db.save_tasks(&rows)?;
    state.db.save_module_records(&module_rows, &data.modules)?;
    Ok(())
}
