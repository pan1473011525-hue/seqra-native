//! Local work-summary settings/history and HTTPS model transport. API keys never
//! enter planner data, SQLite, exported backups, logs or renderer responses.
use rusqlite::{params, Connection, OptionalExtension};
use serde::{Deserialize, Serialize};
use std::{collections::HashMap, path::PathBuf, sync::Mutex, time::Duration};
use tokio::sync::watch;

#[derive(Default)]
pub struct SummaryState { requests: Mutex<HashMap<String, watch::Sender<bool>>> }

#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Configuration { pub endpoint: String, pub model: String }
impl Default for Configuration {
    fn default() -> Self { Self { endpoint: "https://api.deepseek.com".into(), model: "deepseek-v4-flash".into() } }
}
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Settings { configuration: Configuration, has_key: bool }

pub fn normalize_configuration(mut config: Configuration) -> Result<Configuration, String> {
    let mut url = reqwest::Url::parse(config.endpoint.trim()).map_err(|_| "请输入 HTTPS API 基础地址。")?;
    if url.scheme() != "https" || url.host_str().is_none() || !url.username().is_empty() || url.password().is_some() || url.query().is_some() || url.fragment().is_some() {
        return Err("请输入不包含账户、查询参数或片段的 HTTPS API 基础地址。".into());
    }
    let path = url.path().trim_end_matches('/').to_string();
    if path.ends_with("chat/completions") { return Err("请填写基础地址，不要包含 /chat/completions。".into()); }
    url.set_path(&path);
    config.endpoint = url.as_str().trim_end_matches('/').to_string();
    config.model = config.model.trim().to_string();
    if config.model.is_empty() || config.model.len() > 200 { return Err("请填写有效的模型名称。".into()); }
    Ok(config)
}
fn database() -> Result<Connection, String> {
    let path = PathBuf::from(std::env::var("APPDATA").map_err(|_| "APPDATA 未设置。")?).join("Seqra");
    std::fs::create_dir_all(&path).map_err(|_| "无法创建总结存储目录。")?;
    let connection = Connection::open(path.join("summary.sqlite")).map_err(|_| "无法打开总结存储。")?;
    connection.busy_timeout(Duration::from_secs(5)).map_err(|e|e.to_string())?;
    connection.execute_batch("CREATE TABLE IF NOT EXISTS settings (id INTEGER PRIMARY KEY CHECK(id=1), configuration TEXT NOT NULL); CREATE TABLE IF NOT EXISTS history (id TEXT PRIMARY KEY, entry TEXT NOT NULL, created_at TEXT NOT NULL);").map_err(|e|e.to_string())?;
    Ok(connection)
}
fn load_configuration() -> Result<Configuration, String> {
    let json: Option<String> = database()?.query_row("SELECT configuration FROM settings WHERE id=1", [], |r|r.get(0)).optional().map_err(|e|e.to_string())?;
    match json { Some(value) => serde_json::from_str(&value).map_err(|_| "模型设置损坏，请重新保存设置。".into()), None => Ok(Configuration::default()) }
}

#[cfg(windows)]
mod credential {
    use windows_sys::Win32::{Foundation::{GetLastError, ERROR_NOT_FOUND}, Security::Credentials::*};
    fn target(endpoint: &str) -> Vec<u16> { format!("Seqra.WorkSummary.{endpoint}").encode_utf16().chain(Some(0)).collect() }
    pub fn read(endpoint: &str) -> Result<Option<String>, String> {
        let name = target(endpoint); let mut pointer = std::ptr::null_mut();
        unsafe {
            if CredReadW(name.as_ptr(), CRED_TYPE_GENERIC, 0, &mut pointer) == 0 {
                let error = GetLastError();
                return if error == ERROR_NOT_FOUND { Ok(None) } else { Err(format!("无法读取 Windows 凭据（{error}）。")) };
            }
            let value = if (*pointer).CredentialBlobSize == 0 { Ok(String::new()) } else {
                String::from_utf8(std::slice::from_raw_parts((*pointer).CredentialBlob, (*pointer).CredentialBlobSize as usize).to_vec())
            };
            CredFree(pointer.cast());
            value.map(Some).map_err(|_| "已保存的凭据无法读取，请重新保存密钥。".into())
        }
    }
    pub fn save(endpoint: &str, key: &str) -> Result<(), String> {
        if key.len() > CRED_MAX_CREDENTIAL_BLOB_SIZE as usize { return Err("API 密钥过长。".into()); }
        let mut name = target(endpoint); let mut bytes = key.as_bytes().to_vec();
        let mut entry: CREDENTIALW = unsafe { std::mem::zeroed() };
        entry.Type = CRED_TYPE_GENERIC; entry.TargetName = name.as_mut_ptr();
        entry.CredentialBlobSize = bytes.len() as u32; entry.CredentialBlob = bytes.as_mut_ptr();
        entry.Persist = CRED_PERSIST_LOCAL_MACHINE;
        let result = unsafe { CredWriteW(&entry, 0) }; bytes.fill(0);
        if result == 0 { Err(format!("密钥保存失败（{}）。", unsafe { GetLastError() })) } else { Ok(()) }
    }
    pub fn delete(endpoint: &str) -> Result<(), String> {
        let name = target(endpoint);
        if unsafe { CredDeleteW(name.as_ptr(), CRED_TYPE_GENERIC, 0) } == 0 {
            let error = unsafe { GetLastError() };
            if error != ERROR_NOT_FOUND { return Err(format!("密钥删除失败（{error}）。")); }
        }
        Ok(())
    }
}
#[cfg(not(windows))]
mod credential {
    pub fn read(_: &str) -> Result<Option<String>, String> { Err("API 密钥功能需要 Windows 凭据管理器。".into()) }
    pub fn save(_: &str, _: &str) -> Result<(), String> { Err("API 密钥功能需要 Windows 凭据管理器。".into()) }
    pub fn delete(_: &str) -> Result<(), String> { Err("API 密钥功能需要 Windows 凭据管理器。".into()) }
}

#[tauri::command]
pub fn summary_settings() -> Result<Settings, String> {
    let configuration = load_configuration()?;
    let has_key = credential::read(&configuration.endpoint)?.is_some_and(|key| !key.is_empty());
    Ok(Settings { configuration, has_key })
}
#[tauri::command]
pub fn summary_save_settings(configuration: Configuration, key: Option<String>) -> Result<Settings, String> {
    let configuration = normalize_configuration(configuration)?;
    if let Some(key) = key.filter(|value| !value.trim().is_empty()) { credential::save(&configuration.endpoint, key.trim())?; }
    let has_key = credential::read(&configuration.endpoint)?.is_some_and(|key| !key.is_empty());
    if !has_key { return Err("请填写此接口的 API 密钥。".into()); }
    let json = serde_json::to_string(&configuration).map_err(|e|e.to_string())?;
    database()?.execute("INSERT INTO settings(id,configuration) VALUES(1,?1) ON CONFLICT(id) DO UPDATE SET configuration=excluded.configuration", [json]).map_err(|e|e.to_string())?;
    Ok(Settings { configuration, has_key })
}
#[tauri::command]
pub fn summary_delete_key(mut configuration: Configuration) -> Result<(), String> {
    // Deleting an endpoint credential must also work while the model field is empty.
    if configuration.model.trim().is_empty() { configuration.model = "unused".into(); }
    credential::delete(&normalize_configuration(configuration)?.endpoint)
}

#[derive(Deserialize, Serialize)]
pub struct Message { role: String, content: String }
pub(crate) fn summary_http_client() -> reqwest::ClientBuilder {
    reqwest::Client::builder().https_only(true).redirect(reqwest::redirect::Policy::none()).connect_timeout(Duration::from_secs(20)).timeout(Duration::from_secs(180))
}
async fn completion(configuration: Configuration, key: String, messages: Vec<Message>) -> Result<String, String> {
    let client = summary_http_client().build().map_err(|_|"无法初始化安全连接。")?;
    completion_with_client(configuration, key, messages, client).await
}
// The transport is separate so isolated TLS fixtures can exercise the production
// parser and redirect policy without reading Windows credentials or a real model.
pub(crate) async fn completion_with_client(configuration: Configuration, mut key: String, messages: Vec<Message>, client: reqwest::Client) -> Result<String, String> {
    if messages.is_empty() || messages.len() > 4 || messages.iter().any(|m| !["system", "user"].contains(&m.role.as_str())) { return Err("总结请求无效。".into()); }
    if messages.iter().map(|m|m.content.len()).sum::<usize>() > 1_000_000 { return Err("本期记录过多，请缩小范围。".into()); }
    let request = client.post(format!("{}/chat/completions", configuration.endpoint)).bearer_auth(&key)
        .json(&serde_json::json!({"model": configuration.model, "messages": messages, "stream": false})).build().map_err(|_|"无法创建总结请求。")?;
    key.clear();
    let mut response = client.execute(request).await.map_err(|error| if error.is_timeout() { "请求超时，请稍后重试。" } else { "无法连接模型服务，请检查网络和 HTTPS 地址。" })?;
    let status = response.status().as_u16();
    if !(200..300).contains(&status) {
        let detail = match status { 401|403 => "密钥无效或无权限，请检查设置。", 402 => "账户余额不足。", 404 => "接口地址或模型不存在。", 429 => "请求过于频繁或额度受限，请稍后重试。", 300..=399 => "接口发生重定向，请填写最终 HTTPS 基础地址。", _ => "服务暂时不可用，请稍后重试。" };
        return Err(format!("API {status}：{detail}"));
    }
    let mut bytes = Vec::new();
    while let Some(chunk) = response.chunk().await.map_err(|_|"读取模型响应失败。")? {
        if bytes.len() + chunk.len() > 2_000_000 { return Err("模型响应过长，请缩小范围。".into()); }
        bytes.extend_from_slice(&chunk);
    }
    let json: serde_json::Value = serde_json::from_slice(&bytes).map_err(|_|"接口未返回有效 JSON。")?;
    let choice = &json["choices"][0];
    if choice["finish_reason"] == "length" { return Err("模型输出被截断，请更换模型或缩小汇报范围。".into()); }
    choice["message"]["content"].as_str().filter(|s|!s.trim().is_empty()).map(str::to_owned).ok_or_else(||"接口没有返回文字内容，请确认支持 Chat Completions。".into())
}
#[tauri::command]
pub async fn summary_completion(request_id: String, messages: Vec<Message>, state: tauri::State<'_, SummaryState>) -> Result<String, String> {
    uuid::Uuid::parse_str(&request_id).map_err(|_|"请求标识无效。")?;
    let mut cancel = {
        let mut requests = state.requests.lock().map_err(|_|"请求状态不可用。")?;
        if requests.len() >= 128 { requests.retain(|_, tx|tx.receiver_count() > 0); }
        requests.entry(request_id.clone()).or_insert_with(||watch::channel(false).0).subscribe()
    };
    let operation = async {
        if *cancel.borrow() { return Err("生成已取消，原有总结已保留。".into()); }
        let config = normalize_configuration(load_configuration()?)?;
        let key = credential::read(&config.endpoint)?.filter(|value|!value.is_empty()).ok_or("请先在设置中保存 API 密钥。")?;
        tokio::select! { result = completion(config, key, messages) => result, _ = cancel.changed() => Err("生成已取消，原有总结已保留。".into()) }
    }.await;
    state.requests.lock().map_err(|_|"请求状态不可用。")?.remove(&request_id);
    operation
}
#[tauri::command]
pub fn summary_cancel(request_id: String, state: tauri::State<'_, SummaryState>) -> Result<(), String> {
    uuid::Uuid::parse_str(&request_id).map_err(|_|"请求标识无效。")?;
    let mut requests = state.requests.lock().map_err(|_|"请求状态不可用。")?;
    requests.entry(request_id).or_insert_with(||watch::channel(false).0).send_replace(true);
    Ok(())
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct HistoryEntry { id: String, period: String, start: String, end: String, created_at: String, updated_at: String, source: String, concise: bool, saved: SavedSummary }
#[derive(Deserialize, Serialize)]
pub struct SavedSummary { text: String, facts: serde_json::Value, summary: Option<serde_json::Value> }
#[tauri::command]
pub fn summary_history() -> Result<Vec<HistoryEntry>, String> {
    let conn = database()?; let mut query = conn.prepare("SELECT entry FROM history ORDER BY created_at DESC").map_err(|e|e.to_string())?;
    let rows = query.query_map([], |row|row.get::<_,String>(0)).map_err(|e|e.to_string())?;
    rows.map(|row| serde_json::from_str(&row.map_err(|e|e.to_string())?).map_err(|_|"总结历史损坏，未覆盖原文件。".to_string())).collect()
}
#[tauri::command]
pub fn summary_history_add(entry: HistoryEntry) -> Result<(), String> {
    uuid::Uuid::parse_str(&entry.id).map_err(|_|"总结标识无效。")?;
    if entry.saved.text.trim().is_empty() || entry.start > entry.end || entry.period.is_empty() { return Err("总结内容或周期无效。".into()); }
    let json = serde_json::to_string(&entry).map_err(|e|e.to_string())?;
    if json.len() > 4_000_000 { return Err("总结记录过长。".into()); }
    database()?.execute("INSERT INTO history(id,entry,created_at) VALUES(?1,?2,?3)", params![entry.id,json,entry.created_at]).map_err(|e|e.to_string())?;
    Ok(())
}
#[tauri::command]
pub fn summary_history_edit(id: String, text: String) -> Result<(), String> {
    if text.len() > 1_000_000 { return Err("总结正文过长。".into()); }
    let mut conn = database()?; let tx = conn.transaction().map_err(|e|e.to_string())?;
    let json: String = tx.query_row("SELECT entry FROM history WHERE id=?1", [&id], |row|row.get(0)).map_err(|_|"未找到这份总结。")?;
    let mut entry: HistoryEntry = serde_json::from_str(&json).map_err(|_|"总结记录损坏。")?;
    entry.saved.text = text; entry.updated_at = chrono::Utc::now().to_rfc3339();
    tx.execute("UPDATE history SET entry=?1 WHERE id=?2", params![serde_json::to_string(&entry).map_err(|e|e.to_string())?,id]).map_err(|e|e.to_string())?;
    tx.commit().map_err(|e|e.to_string())
}
#[tauri::command]
pub fn summary_history_delete(id: String) -> Result<(), String> { database()?.execute("DELETE FROM history WHERE id=?1", [id]).map_err(|e|e.to_string())?; Ok(()) }
