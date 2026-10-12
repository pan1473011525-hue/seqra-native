use crate::v2_store::V2Database;
use serde::Serialize;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupInfo {
    pub file_name: String, pub path: String, pub file_size: u64, pub created_at: String,
}
pub fn directory() -> Result<PathBuf, String> {
    Ok(PathBuf::from(std::env::var("APPDATA").map_err(|_|"APPDATA not set")?).join("Seqra/backups"))
}
fn info(path: &Path) -> Result<BackupInfo, String> {
    let meta = std::fs::metadata(path).map_err(|e|e.to_string())?;
    let time: chrono::DateTime<chrono::Utc> = meta.modified().map_err(|e|e.to_string())?.into();
    Ok(BackupInfo { file_name: path.file_name().unwrap_or_default().to_string_lossy().into(), path: path.to_string_lossy().into(), file_size: meta.len(), created_at: time.to_rfc3339() })
}
pub fn list() -> Result<Vec<BackupInfo>, String> {
    let dir = directory()?;
    if !dir.exists() { return Ok(vec![]); }
    let mut result = vec![];
    for entry in std::fs::read_dir(dir).map_err(|e|e.to_string())? {
        let entry = entry.map_err(|e|e.to_string())?;
        let name = entry.file_name().to_string_lossy().to_string();
        if entry.file_type().map_err(|e|e.to_string())?.is_file() && name.starts_with("seqra-v2-") && name.ends_with(".sqlite") { result.push(info(&entry.path())?); }
    }
    result.sort_by(|a,b|b.created_at.cmp(&a.created_at).then(b.file_name.cmp(&a.file_name)));
    Ok(result)
}
pub fn create(db: &V2Database, automatic: bool, retention: usize) -> Result<BackupInfo, String> {
    let dir = directory()?;
    std::fs::create_dir_all(&dir).map_err(|e|e.to_string())?;
    let today = chrono::Local::now().format("%Y%m%d").to_string();
    if automatic {
        if let Some(existing) = list()?.into_iter().find(|row|row.file_name.starts_with(&format!("seqra-v2-auto-{today}-"))) { return Ok(existing); }
    }
    let name = format!("seqra-v2-{}-{}-{}.sqlite", if automatic {"auto"} else {"manual"}, chrono::Local::now().format("%Y%m%d-%H%M%S"), uuid::Uuid::new_v4());
    let final_path = dir.join(name);
    let staging = final_path.with_extension("partial");
    if let Err(error) = db.backup_to(&staging) { let _ = std::fs::remove_file(&staging); return Err(error); }
    std::fs::rename(&staging, &final_path).map_err(|e|e.to_string())?;
    // Automatic and manual snapshots share the selected cap. Restore safety copies stay recoverable.
    let regular: Vec<_> = list()?.into_iter().filter(|row|row.file_name.starts_with("seqra-v2-auto-") || row.file_name.starts_with("seqra-v2-manual-")).collect();
    for old in regular.iter().filter(|row|Path::new(&row.path)!=final_path).skip(retention.clamp(1,60)-1) { std::fs::remove_file(&old.path).map_err(|e|format!("备份已创建，但清理旧备份失败: {e}"))?; }
    info(&final_path)
}
