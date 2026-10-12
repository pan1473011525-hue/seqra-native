//! Windows counterparts to AppSettings and the Mac main-window registry.
use std::{fs, path::PathBuf, sync::Mutex};
use std::sync::atomic::{AtomicBool, Ordering};
use tauri::{Manager, WindowEvent};
use tauri::menu::{Menu, MenuItem};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use crate::desktop_preferences_core::{CloseAction, DesktopFile, DesktopPreferences, MonitorArea, SavedFrame, visible_frame};

pub struct DesktopState { file: Mutex<DesktopFile>, path: PathBuf, tray_available: AtomicBool }

fn write_file(path: &std::path::Path, value: &DesktopFile) -> Result<(), String> {
    if let Some(parent) = path.parent() { fs::create_dir_all(parent).map_err(|e| format!("无法创建设置目录：{e}"))?; }
    let temporary = path.with_extension("tmp");
    let bytes = serde_json::to_vec_pretty(value).map_err(|e| e.to_string())?;
    fs::write(&temporary, bytes).map_err(|e| format!("无法写入窗口设置：{e}"))?;
    fs::rename(&temporary, path).map_err(|e| format!("无法保存窗口设置：{e}"))
}

#[cfg(windows)]
fn startup_command() -> Result<String, String> {
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let path = exe.to_str().ok_or("应用路径不是有效 Unicode")?;
    Ok(format!("\"{path}\" --autostart"))
}

#[cfg(windows)]
fn startup_enabled() -> Result<bool, String> {
    use winreg::{RegKey, enums::HKEY_CURRENT_USER};
    let root = RegKey::predef(HKEY_CURRENT_USER);
    let key = match root.open_subkey("Software\\Microsoft\\Windows\\CurrentVersion\\Run") {
        Ok(key) => key,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(false),
        Err(e) => return Err(format!("无法读取开机自启动：{e}")),
    };
    match key.get_value::<String, _>("Seqra") {
        Ok(value) => Ok(!value.trim().is_empty()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(false),
        Err(e) => Err(format!("无法读取开机自启动：{e}")),
    }
}

#[cfg(windows)]
fn set_startup(enabled: bool) -> Result<(), String> {
    use winreg::{RegKey, enums::HKEY_CURRENT_USER};
    let root = RegKey::predef(HKEY_CURRENT_USER);
    let (key, _) = root.create_subkey("Software\\Microsoft\\Windows\\CurrentVersion\\Run").map_err(|e| format!("无法更新开机自启动：{e}"))?;
    if enabled {
        key.set_value("Seqra", &startup_command()?).map_err(|e| format!("无法启用开机自启动：{e}"))
    } else {
        match key.delete_value("Seqra") {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(format!("无法停用开机自启动：{e}")),
        }
    }
}

#[cfg(not(windows))]
fn startup_enabled() -> Result<bool, String> { Ok(false) }
#[cfg(not(windows))]
fn set_startup(_enabled: bool) -> Result<(), String> { Err("开机自启动只能在 Windows 上设置".into()) }

#[tauri::command]
pub fn load_desktop_preferences(state: tauri::State<'_, DesktopState>) -> Result<DesktopPreferences, String> {
    let mut file = state.file.lock().map_err(|e| e.to_string())?;
    file.preferences.launch_at_login = startup_enabled()?;
    Ok(file.preferences.clone())
}

#[tauri::command]
pub fn save_desktop_preferences(preferences: DesktopPreferences, state: tauri::State<'_, DesktopState>) -> Result<DesktopPreferences, String> {
    let mut file = state.file.lock().map_err(|e| e.to_string())?;
    let old_startup = startup_enabled()?;
    // Refresh an enabled entry after moving/upgrading the portable application.
    if old_startup != preferences.launch_at_login || preferences.launch_at_login { set_startup(preferences.launch_at_login)?; }
    let mut next = file.clone();
    next.preferences = preferences.clone();
    if let Err(error) = write_file(&state.path, &next) {
        if old_startup != preferences.launch_at_login { let _ = set_startup(old_startup); }
        return Err(error);
    }
    *file = next;
    Ok(preferences)
}

#[tauri::command]
pub fn open_seqra_data_directory(kind: String) -> Result<(), String> {
    let base = std::env::var_os("APPDATA").ok_or("无法找到 Windows 数据目录")?;
    let directory = match kind.as_str() {
        "data" => PathBuf::from(base).join("Seqra"),
        "backups" => PathBuf::from(base).join("Seqra/backups"),
        _ => return Err("未知的数据目录".into()),
    };
    fs::create_dir_all(&directory).map_err(|e| format!("无法打开目录：{e}"))?;
    #[cfg(windows)]
    {
        let system_root = std::env::var_os("SystemRoot").unwrap_or_else(|| "C:\\Windows".into());
        std::process::Command::new(PathBuf::from(system_root).join("explorer.exe")).arg(&directory).spawn().map_err(|e| format!("无法打开文件资源管理器：{e}"))?;
        Ok(())
    }
    #[cfg(not(windows))]
    { Err("目录打开功能仅支持 Windows".into()) }
}

pub fn show_main_window(app: &tauri::AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.unminimize();
        // A display may have been disconnected while the app was in the tray.
        if !window.is_maximized().unwrap_or(false) {
            if let (Ok(position), Ok(size), Ok(scale), Ok(monitors)) = (window.outer_position(), window.inner_size(), window.scale_factor(), window.available_monitors()) {
                let areas: Vec<_> = monitors.iter().map(monitor_area).collect();
                if scale > 0.0 {
                    let saved = SavedFrame { x: position.x, y: position.y, width: size.width as f64 / scale, height: size.height as f64 / scale, maximized: false };
                    if let Some(visible) = visible_frame(saved, &areas) {
                        if visible.x != saved.x || visible.y != saved.y { let _ = window.set_position(tauri::PhysicalPosition::new(visible.x, visible.y)); }
                    }
                }
            }
        }
        let _ = window.show();
        let _ = window.set_focus();
    }
}

fn monitor_area(m: &tauri::Monitor) -> MonitorArea {
    MonitorArea { x: m.work_area().position.x, y: m.work_area().position.y, width: m.work_area().size.width, height: m.work_area().size.height, scale: m.scale_factor() }
}

fn remember_frame(window: &tauri::WebviewWindow, persist: bool) {
    let app = window.app_handle();
    let Some(state) = app.try_state::<DesktopState>() else { return };
    let Ok(mut file) = state.file.lock() else { return };
    if !file.preferences.restore_window_state { return; }
    if window.is_minimized().unwrap_or(true) { return; }
    let maximized = window.is_maximized().unwrap_or(false);
    if maximized {
        if let Some(frame) = file.frame.as_mut() { frame.maximized = true; }
    } else if let (Ok(position), Ok(size), Ok(scale)) = (window.outer_position(), window.inner_size(), window.scale_factor()) {
        if size.width > 0 && size.height > 0 && scale > 0.0 {
            file.frame = Some(SavedFrame { x: position.x, y: position.y, width: size.width as f64 / scale, height: size.height as f64 / scale, maximized: false });
        }
    }
    if persist { if let Err(error) = write_file(&state.path, &file) { eprintln!("{error}"); } }
}

pub fn persist_desktop_state(app: &tauri::AppHandle) {
    if let Some(window) = app.get_webview_window("main") { remember_frame(&window, true); }
}

pub fn setup(app: &mut tauri::App) -> Result<(), Box<dyn std::error::Error>> {
    let path = app.path().app_config_dir()?.join("desktop-preferences.json");
    let file = fs::read(&path).ok().and_then(|bytes| serde_json::from_slice::<DesktopFile>(&bytes).ok()).unwrap_or_default();
    let saved_frame = if file.preferences.restore_window_state { file.frame } else { None };
    app.manage(DesktopState { file: Mutex::new(file), path, tray_available: AtomicBool::new(false) });
    let open = MenuItem::with_id(app, "seqra-show", "打开序格", true, None::<&str>)?;
    let quit = MenuItem::with_id(app, "seqra-quit", "退出序格", true, None::<&str>)?;
    let menu = Menu::with_items(app, &[&open, &quit])?;
    let mut tray = TrayIconBuilder::with_id("seqra-tray").tooltip("序格 Seqra").menu(&menu).show_menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id.as_ref() {
            "seqra-show" => show_main_window(app),
            "seqra-quit" => { persist_desktop_state(app); app.exit(0); },
            _ => {}
        }).on_tray_icon_event(|tray, event| {
            if matches!(event, TrayIconEvent::Click { button: MouseButton::Left, button_state: MouseButtonState::Up, .. } | TrayIconEvent::DoubleClick { button: MouseButton::Left, .. }) {
                show_main_window(tray.app_handle());
            }
        });
    if let Some(icon) = app.default_window_icon() { tray = tray.icon(icon.clone()); }
    match tray.build(app) {
        Ok(_) => app.state::<DesktopState>().tray_available.store(true, Ordering::Relaxed),
        Err(error) => eprintln!("无法创建通知区域图标，关闭窗口时将最小化到任务栏：{error}"),
    }
    if let Some(window) = app.get_webview_window("main") {
        if let Some(frame) = saved_frame {
            let mut monitors = window.available_monitors()?;
            if let Some(primary) = window.primary_monitor()? { monitors.insert(0, primary); }
            let areas: Vec<_> = monitors.iter().map(monitor_area).collect();
            if let Some(frame) = visible_frame(frame, &areas) {
                window.set_size(tauri::LogicalSize::new(frame.width, frame.height))?;
                window.set_position(tauri::PhysicalPosition::new(frame.x, frame.y))?;
                if frame.maximized { window.maximize()?; }
            }
        }
        remember_frame(&window, false);
        let observed = window.clone();
        window.on_window_event(move |event| match event {
            WindowEvent::CloseRequested { api, .. } => {
                remember_frame(&observed, true);
                let state = observed.app_handle().state::<DesktopState>();
                let action = state.file.lock().map(|f| f.preferences.close_action).unwrap_or(CloseAction::Quit);
                api.prevent_close();
                match action {
                    CloseAction::Hide => {
                        if state.tray_available.load(Ordering::Relaxed) { let _ = observed.hide(); }
                        else { let _ = observed.minimize(); }
                    },
                    CloseAction::Quit => observed.app_handle().exit(0)
                }
            },
            WindowEvent::Moved(_) | WindowEvent::Resized(_) | WindowEvent::ScaleFactorChanged { .. } => remember_frame(&observed, false),
            WindowEvent::Focused(false) => remember_frame(&observed, true),
            _ => {}
        });
    }
    Ok(())
}
