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
mod backups;
mod summary;
mod secure_network;
mod desktop_preferences;
mod desktop_preferences_core;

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
fn create_manual_backup(v2_state: tauri::State<'_, Mutex<V2State>>, retention: Option<usize>) -> Result<backups::BackupInfo, String> {
    backups::create(&v2_state.lock().map_err(|e|e.to_string())?.db, false, retention.unwrap_or(14))
}
#[tauri::command]
fn run_daily_backup_if_needed(v2_state: tauri::State<'_, Mutex<V2State>>, retention: Option<usize>) -> Result<backups::BackupInfo, String> {
    backups::create(&v2_state.lock().map_err(|e|e.to_string())?.db, true, retention.unwrap_or(14))
}
#[tauri::command]
fn restore_v2_backup(v2_state: tauri::State<'_, Mutex<V2State>>, backup_path: String) -> Result<(), String> {
    v2_state.lock().map_err(|e|e.to_string())?.db.restore_from(std::path::Path::new(&backup_path))
}
#[tauri::command]
fn list_backups() -> Result<Vec<backups::BackupInfo>, String> { backups::list() }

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
    let mut child = state.child.lock().map_err(|e| format!("LAN 服务状态锁定失败: {e}"))?;
    let running = match child.as_mut() {
        Some(process) => process.try_wait().map_err(|e| format!("读取 LAN 服务状态失败: {e}"))?.is_none(),
        None => false,
    };
    if !running { *child = None; }
    Ok(LanServerStatus { running, port: 3101, message: if running { "局域网安全同步服务运行中".into() } else { "局域网同步服务未启动".into() } })
}

fn stop_lan_server_process(state: &LanServerState) -> Result<(), String> {
    let mut guard = state.child.lock().map_err(|e| format!("LAN 服务状态锁定失败: {e}"))?;
    if let Some(mut process) = guard.take() {
        if process.try_wait().map_err(|e| e.to_string())?.is_none() {
            process.kill().map_err(|e| format!("无法停止同步服务: {e}"))?;
            let _ = process.wait();
        }
    }
    Ok(())
}

fn capture_server_log(reader: impl Read + Send + 'static, output: std::sync::Arc<Mutex<String>>) {
    std::thread::spawn(move || {
        let mut reader = reader;
        let mut bytes = [0u8; 2048];
        loop {
            match reader.read(&mut bytes) {
                Ok(0) | Err(_) => break,
                Ok(count) => if let Ok(mut text) = output.lock() {
                    text.push_str(&String::from_utf8_lossy(&bytes[..count]));
                    // Drain by characters so UTF-8 diagnostic text stays valid.
                    if text.len() > 32768 { *text = text.chars().rev().take(16000).collect::<String>().chars().rev().collect(); }
                },
            }
        }
    });
}

fn local_server_health_ready() -> bool {
    use std::io::Write;
    let address = std::net::SocketAddr::from(([127, 0, 0, 1], 3100));
    let Ok(mut stream) = std::net::TcpStream::connect_timeout(&address, Duration::from_millis(150)) else { return false };
    let _ = stream.set_read_timeout(Some(Duration::from_millis(300)));
    let _ = stream.set_write_timeout(Some(Duration::from_millis(150)));
    if stream.write_all(b"GET /health HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n").is_err() { return false; }
    let mut response = String::new();
    if stream.take(16384).read_to_string(&mut response).is_err() { return false; }
    response.starts_with("HTTP/1.1 200") && response.contains("seqra-lan-server")
}

#[tauri::command]
fn start_lan_server(app: tauri::AppHandle, state: tauri::State<'_, LanServerState>) -> Result<LanServerStatus, String> {
    // Serialize the full startup, not only assignment of the child handle.
    let mut guard = state.child.lock().map_err(|e| format!("LAN 服务状态锁定失败: {e}"))?;
    if let Some(child) = guard.as_mut() {
        if child.try_wait().map_err(|e| e.to_string())?.is_none() { return Ok(LanServerStatus { running: true, port: 3101, message: "局域网安全同步服务运行中".into() }); }
    }
    *guard = None;
    let (node, server) = lan_server_paths(&app)?;
    let data_dir = std::path::PathBuf::from(std::env::var("APPDATA").map_err(|_| "无法定位 Seqra 本地数据目录")?).join("Seqra");
    let mut child = Command::new(&node).arg("src/index.js").current_dir(&server)
        .env("PORT", "3100").env("LAN_PORT", "3101").env("SEQRA_DATA_DIR", &data_dir)
        .stdout(Stdio::piped()).stderr(Stdio::piped()).creation_flags(0x08000000).spawn()
        .map_err(|e| format!("无法启动同步服务: {e}"))?;
    let output = std::sync::Arc::new(Mutex::new(String::new()));
    if let Some(stdout) = child.stdout.take() { capture_server_log(stdout, output.clone()); }
    if let Some(stderr) = child.stderr.take() { capture_server_log(stderr, output.clone()); }
    let pid = child.id().to_string();
    let deadline = std::time::Instant::now() + Duration::from_secs(15);
    loop {
        if let Some(exit) = child.try_wait().map_err(|e| e.to_string())? {
            let detail = output.lock().map(|s| s.clone()).unwrap_or_default();
            return Err(format!("同步服务启动失败（{exit}）：{detail}"));
        }
        let owned = fs::read_to_string(data_dir.join("security/server.pid")).map(|value| value.trim() == pid).unwrap_or(false);
        if owned && local_server_health_ready() {
            *guard = Some(child);
            return Ok(LanServerStatus { running: true, port: 3101, message: "局域网安全同步服务已就绪".into() });
        }
        if std::time::Instant::now() >= deadline {
            let _ = child.kill(); let _ = child.wait();
            let detail = output.lock().map(|s| s.clone()).unwrap_or_default();
            return Err(format!("同步服务启动超时，请检查 3100/3101 端口或防火墙：{detail}"));
        }
        std::thread::sleep(Duration::from_millis(100));
    }
}

#[tauri::command]
fn stop_lan_server(state: tauri::State<'_, LanServerState>) -> Result<LanServerStatus, String> {
    stop_lan_server_process(&state)?;
    Ok(LanServerStatus { running: false, port: 3101, message: "局域网同步服务已停止".into() })
}

#[tauri::command]
fn lan_server_status(state: tauri::State<'_, LanServerState>) -> Result<LanServerStatus, String> { server_status(&state) }

// ── Device identity + request signing (server/src/security.js contract) ──

#[tauri::command]
fn get_or_create_device_identity() -> Result<DeviceIdentity, String> {
    identity::get_or_create_identity()
}

#[tauri::command]
fn sign_seqra_request(method: String, path: String, body: String) -> Result<identity::SeqraSignature, String> {
    identity::sign_request(&method, &path, &body)
}

#[tauri::command]
fn load_work_activities_v2(state: tauri::State<'_, Mutex<V2State>>) -> Result<Vec<v2_store::WorkActivity>, String> {
    state.lock().map_err(|e|e.to_string())?.db.summary_activities()
}
#[tauri::command]
fn prepare_sync_authority_v2(state: tauri::State<'_, Mutex<V2State>>, server_id: String) -> Result<bool,String> {
    state.lock().map_err(|e|e.to_string())?.db.prepare_sync_authority(&server_id)
}
#[tauri::command]
fn load_daily_focus_outbox_v2(state: tauri::State<'_, Mutex<V2State>>) -> Result<Vec<v2_store::FocusMutation>, String> {
    state.lock().map_err(|e|e.to_string())?.db.load_focus_outbox()
}
#[tauri::command]
fn acknowledge_daily_focus_outbox_v2(state: tauri::State<'_, Mutex<V2State>>, ids: Vec<String>) -> Result<(), String> {
    state.lock().map_err(|e|e.to_string())?.db.acknowledge_focus_outbox(&ids)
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
        .plugin(tauri_plugin_single_instance::init(|app, _, _| desktop_preferences::show_main_window(app)))
        .setup(desktop_preferences::setup)
        .manage(summary::SummaryState::default())
        .plugin(tauri_plugin_dialog::init())
        .manage(app_state)
        .manage(v2_state)
        .manage(lan_server_state)
        .invoke_handler(tauri::generate_handler![
            load_work_activities_v2,
            load_daily_focus_outbox_v2,
            prepare_sync_authority_v2,
            acknowledge_daily_focus_outbox_v2,
            desktop_preferences::open_seqra_data_directory,
            desktop_preferences::load_desktop_preferences,
            desktop_preferences::save_desktop_preferences,
            summary::summary_settings,
            summary::summary_save_settings,
            summary::summary_delete_key,
            summary::summary_completion,
            summary::summary_cancel,
            summary::summary_history,
            summary::summary_history_add,
            summary::summary_history_edit,
            summary::summary_history_delete,
            secure_network::seqra_http_request,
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
            create_manual_backup,
            list_backups,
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
        ])
        .build(tauri::generate_context!())
        .expect("error while building Seqra Windows Tauri app")
        .run(|app_handle: &tauri::AppHandle, event| {
            if matches!(event, tauri::RunEvent::ExitRequested { .. } | tauri::RunEvent::Exit) {
                desktop_preferences::persist_desktop_state(app_handle);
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
