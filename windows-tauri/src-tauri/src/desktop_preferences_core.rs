//! Portable policy for desktop preferences and restoring a visible window.
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum CloseAction { Hide, Quit }

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase", default)]
pub struct DesktopPreferences {
    pub launch_at_login: bool,
    pub close_action: CloseAction,
    pub restore_window_state: bool,
}
impl Default for DesktopPreferences {
    fn default() -> Self {
        Self { launch_at_login: false, close_action: CloseAction::Hide, restore_window_state: true }
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SavedFrame {
    pub x: i32,
    pub y: i32,
    /// Logical client size preserves density when moving between DPI scales.
    pub width: f64,
    pub height: f64,
    #[serde(default)]
    pub maximized: bool,
}

#[derive(Debug, Clone, Copy)]
pub struct MonitorArea {
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
    pub scale: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
pub struct DesktopFile {
    pub preferences: DesktopPreferences,
    pub frame: Option<SavedFrame>,
}

/// Keep the entire title bar and as much content as possible on a live display.
/// Disconnected displays fall back to the primary monitor supplied first.
pub fn visible_frame(saved: SavedFrame, monitors: &[MonitorArea]) -> Option<SavedFrame> {
    if !saved.width.is_finite() || !saved.height.is_finite() || saved.width <= 0.0 || saved.height <= 0.0 {
        return None;
    }
    let valid = |m: &&MonitorArea| m.width > 0 && m.height > 0 && m.scale.is_finite() && m.scale > 0.0;
    let containing = monitors.iter().filter(valid).find(|m| {
        i64::from(saved.x) >= i64::from(m.x) && i64::from(saved.x) < i64::from(m.x) + i64::from(m.width)
            && i64::from(saved.y) >= i64::from(m.y) && i64::from(saved.y) < i64::from(m.y) + i64::from(m.height)
    });
    let monitor = containing.or_else(|| monitors.iter().find(valid))?;
    // Native minimum sizes still apply; small displays retain an accessible title bar.
    let width = saved.width.max(1040.0).min((monitor.width as f64 / monitor.scale).max(1040.0));
    let height = saved.height.max(680.0).min(((monitor.height as f64 - 40.0) / monitor.scale).max(680.0));
    let max_x = i64::from(monitor.x) + (i64::from(monitor.width) - (width * monitor.scale).round() as i64).max(0);
    let max_y = i64::from(monitor.y) + (i64::from(monitor.height) - (height * monitor.scale).round() as i64 - 40).max(0);
    let x = if containing.is_some() { i64::from(saved.x).clamp(i64::from(monitor.x), max_x) } else { i64::from(monitor.x) };
    let y = if containing.is_some() { i64::from(saved.y).clamp(i64::from(monitor.y), max_y) } else { i64::from(monitor.y) };
    Some(SavedFrame { x: x as i32, y: y as i32, width, height, maximized: saved.maximized })
}

#[cfg(test)]
mod tests {
    use super::*;
    fn frame(x: i32, y: i32) -> SavedFrame { SavedFrame { x, y, width: 1248.0, height: 760.0, maximized: false } }
    fn primary() -> MonitorArea { MonitorArea { x: 0, y: 0, width: 1920, height: 1040, scale: 1.0 } }
    #[test]
    fn defaults_match_mac_and_partial_preferences_migrate() {
        let p: DesktopPreferences = serde_json::from_str("{\"closeAction\":\"quit\"}").unwrap();
        assert_eq!(p.close_action, CloseAction::Quit);
        assert!(p.restore_window_state);
        assert!(!p.launch_at_login);
        assert_eq!(DesktopPreferences::default().close_action, CloseAction::Hide);
    }
    #[test]
    fn disconnected_display_returns_to_primary() {
        let restored = visible_frame(frame(3840, 200), &[primary()]).unwrap();
        assert_eq!((restored.x, restored.y), (0, 0));
        assert_eq!(restored.width, 1248.0);
    }
    #[test]
    fn negative_display_and_dpi_keep_logical_size() {
        let second = MonitorArea { x: -2560, y: 0, width: 2560, height: 1400, scale: 1.5 };
        let restored = visible_frame(frame(-2400, 100), &[primary(), second]).unwrap();
        assert_eq!((restored.x, restored.y, restored.width), (-2400, 100, 1248.0));
    }
    #[test]
    fn offscreen_edges_and_huge_dimensions_are_clamped() {
        let restored = visible_frame(frame(1880, 1010), &[primary()]).unwrap();
        assert!(restored.x <= 672 && restored.y <= 240);
        let huge = SavedFrame { width: 100000.0, height: 100000.0, maximized: true, ..frame(20, 20) };
        let restored = visible_frame(huge, &[primary()]).unwrap();
        assert_eq!((restored.width, restored.height), (1920.0, 1000.0));
        assert!(restored.maximized);
    }
    #[test]
    fn corrupt_geometry_is_ignored() {
        assert!(visible_frame(SavedFrame { width: f64::NAN, ..frame(0, 0) }, &[primary()]).is_none());
        assert!(visible_frame(frame(0, 0), &[]).is_none());
    }
}
