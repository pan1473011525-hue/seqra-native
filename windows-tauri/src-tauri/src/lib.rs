use serde::Serialize;

mod schema;

#[derive(Serialize)]
struct PlannerData {
    tasks: Vec<PlannerTask>,
    modules: Vec<String>,
}

#[derive(Serialize)]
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
    deleted_at: Option<String>,
}

#[tauri::command]
fn load_planner_data() -> PlannerData {
    let _schema_ready_for_sqlite_repository = schema::SCHEMA_SQL;

    PlannerData {
        modules: vec![
            "内容生产".into(),
            "客户交付".into(),
            "运营管理".into(),
            "效率工具".into(),
            "其他".into(),
        ],
        tasks: vec![
            PlannerTask {
                id: "a4c3e2d2-5a8a-41f1-a40a-001".into(),
                title: "门店展厅竖版视频制作".into(),
                module: "内容生产".into(),
                owner: "我".into(),
                start: "2026-06-22".into(),
                end: "2026-06-22".into(),
                order: 10.0,
                priority: "高".into(),
                status: "推进中".into(),
                note_color: "wheat".into(),
                note: "将小马可两个横屏视频合并剪辑，优先处理开场节奏。".into(),
                deleted_at: None,
            },
            PlannerTask {
                id: "a4c3e2d2-5a8a-41f1-a40a-002".into(),
                title: "剪辑制作小马可魔性短视频".into(),
                module: "内容生产".into(),
                owner: "我".into(),
                start: "2026-06-22".into(),
                end: "2026-06-26".into(),
                order: 20.0,
                priority: "中".into(),
                status: "推进中".into(),
                note_color: "wheat".into(),
                note: "第一期疯狂打字已经录制好了，今天对齐节奏点。".into(),
                deleted_at: None,
            },
        ],
    }
}

pub fn run() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![load_planner_data])
        .run(tauri::generate_context!())
        .expect("error while running Xiaoma Planner Windows Tauri app");
}
