#![allow(dead_code)]
#[path = "../../../src-tauri/src/v2_store.rs"]
mod v2_store;

#[test]
fn backup_restore_preserves_data_and_rejects_invalid_files() {
    let root = std::env::temp_dir().join(format!("seqra-storage-test-{}", uuid::Uuid::new_v4()));
    std::fs::create_dir_all(&root).unwrap();
    std::env::set_var("APPDATA", &root);
    let db = v2_store::V2Database::open().unwrap();
    let data: v2_store::PlannerV2Data = serde_json::from_value(serde_json::json!({
        "spaces": [{"id":"space", "name":"测试空间", "description":"", "icon":"folder", "createdAt":"2026-10-12T00:00:00Z", "updatedAt":"2026-10-12T00:00:00Z", "version":0,"syncStatus":"pending_create","lastModifiedBy":"windows"}],
        "tasks":[], "spaceModules":[], "cycles":[]
    })).unwrap();
    db.save(&data).unwrap();
    let backup = root.join("saved.sqlite");
    db.backup_to(&backup).unwrap();
    let mut newer = data.clone();
    newer.spaces[0].name = "恢复前的新名称".into();
    db.save(&newer).unwrap();
    let invalid = root.join("invalid.sqlite");
    std::fs::write(&invalid, b"not a database").unwrap();
    assert!(db.restore_from(&invalid).is_err());
    assert_eq!(db.load().unwrap().spaces[0].name, "恢复前的新名称");
    db.restore_from(&backup).unwrap();
    assert_eq!(db.load().unwrap().spaces[0].name, "测试空间");
    let backups = std::fs::read_dir(root.join("Seqra/backups")).unwrap().collect::<Result<Vec<_>,_>>().unwrap();
    let safety = backups.iter().find(|e| e.file_name().to_string_lossy().starts_with("seqra-v2-before-restore-")).unwrap();
    let c = rusqlite::Connection::open(safety.path()).unwrap();
    let name: String = c.query_row("SELECT name FROM spaces WHERE id='space'", [], |r|r.get(0)).unwrap();
    assert_eq!(name, "恢复前的新名称");
    drop(c); drop(db);
    std::fs::remove_dir_all(root).unwrap();
}
