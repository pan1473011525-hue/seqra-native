#![allow(dead_code)]
#[path = "../../../src-tauri/src/v2_store.rs"]
mod v2_store;
#[path = "../../../src-tauri/src/backups.rs"]
mod backups;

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
    drop(c);
    let mut fixture = data.clone();
    fixture.tasks = serde_json::from_value(serde_json::json!([
      {"id":"root","title":"主任务","note":"原说明","status":"待开始","priority":"中","noteColor":"paper","owner":"我","start":"2026-10-12","end":"2026-10-12","createdAt":"2026-10-12T00:00:00Z","updatedAt":"2026-10-12T00:00:00Z","spaceId":"space"},
      {"id":"step","title":"子任务","note":"","status":"待开始","priority":"中","noteColor":"paper","owner":"我","start":"2026-10-12","end":"2026-10-12","createdAt":"2026-10-12T00:00:00Z","updatedAt":"2026-10-12T00:00:00Z","spaceId":"space","parentTaskId":"root"}
    ])).unwrap();
    db.save(&fixture).unwrap();
    assert!(db.summary_activities().unwrap().is_empty(), "creation is not completion evidence");
    fixture.tasks[0].note="新增备注".into();
    db.save(&fixture).unwrap();
    assert_eq!(db.summary_activities().unwrap()[0].kind,"备注更新（非完成证据）");
    fixture.tasks[1].status="已完成".into();
    fixture.tasks[1].started_at=Some("2026-10-12T01:00:00Z".into());
    fixture.tasks[1].completed_at=Some("2026-10-12T02:00:00Z".into());
    db.save(&fixture).unwrap();
    assert_eq!(db.load().unwrap().tasks[1].completed_at,fixture.tasks[1].completed_at);
    assert_eq!(db.summary_activities().unwrap().len(),2);
    db.save(&fixture).unwrap();
    assert_eq!(db.summary_activities().unwrap().len(),2,"sync acknowledgement does not duplicate activity");
    let broken=rusqlite::Connection::open(root.join("Seqra/seqra-v2.sqlite")).unwrap();
    broken.execute_batch("CREATE TRIGGER reject_task BEFORE UPDATE ON tasks WHEN NEW.id='step' BEGIN SELECT RAISE(ABORT,'simulated disk failure'); END;").unwrap();
    let mut invalid=fixture.clone();invalid.tasks[0].note="不能持久化".into();invalid.tasks[1].status="推进中".into();
    assert!(db.save(&invalid).is_err());
    assert_eq!(db.load().unwrap().tasks[0].note,"新增备注","task batch rolls back atomically");
    assert_eq!(db.summary_activities().unwrap().len(),2,"activity rolls back with failed task transaction");
    broken.execute_batch("DROP TRIGGER reject_task").unwrap();drop(broken);
    db.save_daily_focus("2026-10-12", &["root".into()]).unwrap();
    assert_eq!(db.load_focus_outbox().unwrap().len(),1);
    assert!(db.save_daily_focus("2026-10-12", &["step".into()]).is_err());
    assert_eq!(db.load_daily_focus("2026-10-12").unwrap(),["root"],"invalid focus keeps previous placement and outbox");
    db.replace_daily_focus_from_sync(&[]).unwrap();
    assert_eq!(db.load_daily_focus("2026-10-12").unwrap(),["root"],"pending intent survives pull");
    let sent=db.load_focus_outbox().unwrap();
    db.save_daily_focus("2026-10-12", &[]).unwrap();
    db.acknowledge_focus_outbox(&sent.iter().map(|m|m.id.clone()).collect::<Vec<_>>()).unwrap();
    assert_eq!(db.load_focus_outbox().unwrap().len(),1,"acknowledges only actual sent operation IDs");
    assert_eq!(db.load_focus_outbox().unwrap()[0].kind,"remove");
    let last=db.load_focus_outbox().unwrap()[0].id.clone();db.acknowledge_focus_outbox(&[last]).unwrap();
    db.replace_daily_focus_from_sync(&[]).unwrap();assert!(db.load_daily_focus_all().unwrap().is_empty());
    // Server identity survives reload/backup; changing sources cannot reuse another server's revisions.
    assert!(db.prepare_sync_authority("server-one").unwrap());
    assert!(!db.prepare_sync_authority("server-one").unwrap());
    db.save_daily_focus("2026-10-12", &["root".into()]).unwrap();
    let ids=db.load_focus_outbox().unwrap().into_iter().map(|m|m.id).collect::<Vec<_>>();db.acknowledge_focus_outbox(&ids).unwrap();
    assert!(db.prepare_sync_authority("server-two").unwrap());
    assert_eq!(db.load().unwrap().tasks[0].version,0);
    assert_eq!(db.load_focus_outbox().unwrap().len(),1,"existing focus seeded on new authority");
    assert_eq!(db.load_focus_outbox().unwrap()[0].kind,"add");
    let automatic=backups::create(&db,true,2).unwrap();
    assert_eq!(backups::create(&db,true,2).unwrap().path,automatic.path,"daily backup is idempotent");
    backups::create(&db,false,2).unwrap();backups::create(&db,false,2).unwrap();
    assert_eq!(backups::list().unwrap().iter().filter(|row|!row.file_name.contains("before-restore")).count(),2,"shared automatic/manual retention");
    let quoted=root.join("backup ' safe.sqlite");db.backup_to(&quoted).unwrap();
    let old=rusqlite::Connection::open(&quoted).unwrap();old.execute_batch("ALTER TABLE tasks DROP COLUMN started_at; ALTER TABLE tasks DROP COLUMN completed_at;").unwrap();drop(old);
    db.restore_from(&quoted).unwrap();assert_eq!(db.load().unwrap().tasks.len(),2,"restore migrates previous v2 schema");
    let corrupted=root.join("bad-spaces.sqlite");db.backup_to(&corrupted).unwrap();
    let broken=rusqlite::Connection::open(&corrupted).unwrap();broken.execute_batch("ALTER TABLE spaces RENAME COLUMN name TO invalid_name;").unwrap();drop(broken);
    assert!(db.restore_from(&corrupted).is_err(),"malformed space schema never replaces live data");
    assert_eq!(db.load().unwrap().spaces[0].name,"测试空间");
    let bad_reference=root.join("bad-reference.sqlite");db.backup_to(&bad_reference).unwrap();
    let broken=rusqlite::Connection::open(&bad_reference).unwrap();broken.execute_batch("PRAGMA foreign_keys=OFF; UPDATE tasks SET space_id='missing-space';").unwrap();drop(broken);
    assert!(db.restore_from(&bad_reference).is_err(),"invalid foreign key never replaces live data");
    let mut focus_fixture=db.load().unwrap();focus_fixture.tasks.push({let mut t=focus_fixture.tasks[0].clone();t.id="another".into();t});db.save(&focus_fixture).unwrap();
    db.save_daily_focus("2026-10-12", &["root".into()]).unwrap();
    focus_fixture.tasks[0].deleted_at=Some("2026-10-12T12:00:00Z".into());db.save(&focus_fixture).unwrap();
    assert!(db.load_daily_focus("2026-10-12").unwrap().is_empty(),"deleted task cannot leave hidden blocking focus");
    db.save_daily_focus("2026-10-12", &["another".into()]).unwrap();assert_eq!(db.load_daily_focus("2026-10-12").unwrap(),["another"]);
    drop(db);
    let migration_root=root.join("migration");std::fs::create_dir_all(&migration_root).unwrap();std::env::set_var("APPDATA", &migration_root);
    let legacy_path=root.join("legacy.sqlite");let legacy=rusqlite::Connection::open(&legacy_path).unwrap();
    legacy.execute_batch(include_str!("../../../src-tauri/src/schema.rs").split("r#\"").nth(1).unwrap().split("\"#;").next().unwrap()).unwrap();
    legacy.execute_batch("INSERT INTO users VALUES('local_user','我','2026-10-12','2026-10-12'); INSERT INTO projects VALUES('p','旧项目',NULL,'2026-10-12','2026-10-12',NULL); INSERT INTO tasks(id,title,module,status,priority,note_color,project_id,start_date,due_date,created_at,updated_at) VALUES('t','旧任务','旧模块','待开始','中','paper','p','2026-10-12','2026-10-12','2026-10-12','2026-10-12');").unwrap();drop(legacy);
    let migrated=v2_store::V2Database::open().unwrap();assert_eq!(migrated.migrate_from_legacy(&legacy_path).unwrap(),1);
    assert_eq!(migrated.load().unwrap().tasks[0].space_id.as_deref(),Some("p"));assert_eq!(migrated.load().unwrap().spaces[0].description,"");
    assert!(migrated.migrate_from_legacy(&legacy_path).is_err(),"migration does not replay over current data");drop(migrated);
    std::fs::remove_dir_all(root).unwrap();
}
