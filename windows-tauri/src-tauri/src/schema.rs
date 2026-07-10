pub const SCHEMA_SQL: &str = r#"
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS projects (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);

CREATE TABLE IF NOT EXISTS tasks (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    module TEXT NOT NULL,
    status TEXT NOT NULL,
    priority TEXT NOT NULL,
    note_color TEXT NOT NULL,
    owner_id TEXT NOT NULL DEFAULT 'local_user',
    owner_name TEXT NOT NULL DEFAULT '我',
    project_id TEXT,
    start_date TEXT NOT NULL,
    due_date TEXT NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,
    version INTEGER NOT NULL DEFAULT 1,
    last_modified_by TEXT NOT NULL DEFAULT 'local_user',
    sync_status TEXT NOT NULL DEFAULT 'synced',
    sort_order REAL NOT NULL DEFAULT 0,
    FOREIGN KEY(owner_id) REFERENCES users(id),
    FOREIGN KEY(project_id) REFERENCES projects(id)
);

CREATE TABLE IF NOT EXISTS modules (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    sort_order REAL NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);

CREATE TABLE IF NOT EXISTS sync_state (
    id TEXT PRIMARY KEY,
    entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    local_version INTEGER NOT NULL DEFAULT 1,
    remote_version INTEGER,
    sync_status TEXT NOT NULL,
    last_synced_at TEXT,
    last_error TEXT,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS daily_task_placements (
    id TEXT PRIMARY KEY,
    task_id TEXT NOT NULL,
    date TEXT NOT NULL,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);

CREATE TABLE IF NOT EXISTS task_canvas_items (
    id TEXT PRIMARY KEY,
    task_id TEXT NOT NULL,
    item_type TEXT NOT NULL,
    text_content TEXT,
    image_path TEXT,
    x REAL NOT NULL,
    y REAL NOT NULL,
    width REAL NOT NULL,
    height REAL NOT NULL,
    z_index INTEGER NOT NULL DEFAULT 0,
    rotation REAL NOT NULL DEFAULT 0,
    text_font_size REAL NOT NULL DEFAULT 17,
    text_color TEXT NOT NULL DEFAULT '#1F1F1F',
    text_bold INTEGER NOT NULL DEFAULT 0,
    text_italic INTEGER NOT NULL DEFAULT 0,
    text_alignment TEXT NOT NULL DEFAULT 'left',
    group_id TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_tasks_dates ON tasks(start_date, due_date);
CREATE INDEX IF NOT EXISTS idx_tasks_deleted ON tasks(deleted_at);
CREATE INDEX IF NOT EXISTS idx_tasks_module ON tasks(module);
CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);
CREATE INDEX IF NOT EXISTS idx_tasks_sort ON tasks(sort_order);
CREATE INDEX IF NOT EXISTS idx_tasks_sync_status ON tasks(sync_status);
CREATE INDEX IF NOT EXISTS idx_sync_state_entity ON sync_state(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_daily_task_placements_date ON daily_task_placements(date);
CREATE INDEX IF NOT EXISTS idx_daily_task_placements_task_id ON daily_task_placements(task_id);
CREATE INDEX IF NOT EXISTS idx_daily_task_placements_active ON daily_task_placements(date, deleted_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_daily_task_placements_unique_active
    ON daily_task_placements(date, task_id)
    WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_task_canvas_items_task ON task_canvas_items(task_id, deleted_at, z_index);
"#;
