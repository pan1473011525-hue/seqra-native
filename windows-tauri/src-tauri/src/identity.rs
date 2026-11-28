//! Seqra device identity + request signing.
//!
//! The Windows desktop is both a LAN server host (localhost requests are
//! signature-exempt) and a sync client of a *remote* Seqra server (e.g. the
//! macOS host). When talking to a remote server the shared `server/` security
//! layer requires every non-public request to carry a P-256 ECDSA-SHA256
//! signature over the canonical request string.
//!
//! The private key never leaves this module: the frontend only receives the
//! device id + public key (for pairing) and asks this module to sign each
//! request. Private key bytes are protected by Windows DPAPI for the current
//! user. Existing plaintext identities are migrated without changing the key.

use base64::Engine;
use ecdsa::signature::Signer;
use p256::ecdsa::{Signature, SigningKey};
use p256::SecretKey;
use rand_core::OsRng;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

const IDENTITY_FILE: &str = "device-identity.json";
static IDENTITY_LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());

#[derive(Serialize, Clone)]
#[serde(rename_all = "camelCase")]
pub struct DeviceIdentity {
    pub device_id: String,
    pub public_key_raw_base64: String,
    pub public_key_format: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SeqraSignature {
    pub timestamp: i64,
    pub nonce: String,
    pub signature: String,
}

#[derive(Serialize, Deserialize)]
struct StoredIdentity {
    device_id: String,
    #[serde(default)]
    private_key_base64: String,
    #[serde(default)]
    protected_key_base64: String,
}

fn seqra_data_dir() -> Result<PathBuf, String> {
    if let Ok(dir) = std::env::var("APPDATA") {
        return Ok(PathBuf::from(dir).join("Seqra"));
    }
    if let Ok(home) = std::env::var("USERPROFILE") {
        return Ok(PathBuf::from(home).join("AppData").join("Roaming").join("Seqra"));
    }
    if let Ok(home) = std::env::var("HOME") {
        return Ok(PathBuf::from(home).join(".seqra"));
    }
    Err("无法定位 Seqra 数据目录".to_string())
}

fn identity_path() -> Result<PathBuf, String> {
    Ok(seqra_data_dir()?.join(IDENTITY_FILE))
}

fn base64_encode(bytes: &[u8]) -> String {
    base64::engine::general_purpose::STANDARD.encode(bytes)
}

fn base64_decode(value: &str) -> Result<Vec<u8>, String> {
    base64::engine::general_purpose::STANDARD
        .decode(value)
        .map_err(|e| format!("设备密钥数据无效: {e}"))
}

fn load_stored() -> Result<Option<StoredIdentity>, String> {
    let path = identity_path()?;
    if !path.exists() {
        return Ok(None);
    }
    let text = std::fs::read_to_string(&path).map_err(|e| format!("读取设备身份失败: {e}"))?;
    let mut stored: StoredIdentity = serde_json::from_str(&text).map_err(|e| format!("设备身份文件损坏: {e}"))?;
    if stored.protected_key_base64.is_empty() && !stored.private_key_base64.is_empty() {
        let key = base64_decode(&stored.private_key_base64)?;
        stored.protected_key_base64 = base64_encode(&protect_key(&key)?);
        stored.private_key_base64.clear();
        save_stored(&stored)?;
    }
    Ok(Some(stored))
}

fn save_stored(identity: &StoredIdentity) -> Result<(), String> {
    let path = identity_path()?;
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent).map_err(|e| format!("创建设备身份目录失败: {e}"))?;
    }
    let json = serde_json::to_string_pretty(identity).map_err(|e| format!("序列化设备身份失败: {e}"))?;
    let temporary = path.with_extension(format!("{}.tmp", uuid::Uuid::new_v4()));
    let result = (|| {
        use std::io::Write;
        let mut file = std::fs::OpenOptions::new().write(true).create_new(true).open(&temporary)?;
        file.write_all(json.as_bytes())?;
        file.sync_all()?;
        drop(file);
        std::fs::rename(&temporary, &path)
    })();
    if result.is_err() { let _ = std::fs::remove_file(&temporary); }
    result.map_err(|e| format!("写入设备身份失败: {e}"))
}

/// Returns the stable device identity, creating and persisting a fresh
/// P-256 key pair on first use.
pub fn get_or_create_identity() -> Result<DeviceIdentity, String> {
    let _guard = IDENTITY_LOCK.lock().map_err(|_| "设备身份锁定失败")?;
    let stored = match load_stored()? {
        Some(stored) => stored,
        None => {
            let secret = SecretKey::random(&mut OsRng);
            let stored = StoredIdentity {
                device_id: uuid::Uuid::new_v4().to_string(),
                private_key_base64: String::new(),
                protected_key_base64: base64_encode(&protect_key(&secret.to_bytes())?),
            };
            save_stored(&stored)?;
            stored
        }
    };

    let secret_bytes = unprotect_key(&base64_decode(&stored.protected_key_base64)?)?;
    let secret = SecretKey::from_slice(&secret_bytes).map_err(|_| "设备私钥无法解析".to_string())?;
    let signing_key = SigningKey::from(&secret);
    // Uncompressed P-256 point: 0x04 || X(32) || Y(32) — 65 bytes.
    let raw = signing_key.verifying_key().to_encoded_point(false);
    Ok(DeviceIdentity {
        device_id: stored.device_id,
        public_key_raw_base64: base64_encode(raw.as_bytes()),
        public_key_format: "p256-raw".to_string(),
    })
}

fn sha256_base64(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    base64_encode(&hasher.finalize())
}

fn now_millis() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

/// Signs a Seqra request per `server/src/security.js` canonicalRequest:
/// `METHOD\npath\ntimestamp\nnonce\nsha256Base64(body)`.
pub fn sign_request(method: &str, path: &str, body: &str) -> Result<SeqraSignature, String> {
    let _guard = IDENTITY_LOCK.lock().map_err(|_| "设备身份锁定失败")?;
    let stored = load_stored()?
        .ok_or_else(|| "设备身份未初始化，请先获取设备身份".to_string())?;
    let secret_bytes = unprotect_key(&base64_decode(&stored.protected_key_base64)?)?;
    let secret = SecretKey::from_slice(&secret_bytes).map_err(|_| "设备私钥无法解析".to_string())?;
    let signing_key = SigningKey::from(&secret);

    let timestamp = now_millis();
    let nonce = uuid::Uuid::new_v4().to_string();
    let canonical = format!("{}\n{}\n{}\n{}\n{}", method.to_uppercase(), path, timestamp, nonce, sha256_base64(body.as_bytes()));

    let signature: Signature = signing_key.sign(canonical.as_bytes());
    let der = signature.to_der();

    Ok(SeqraSignature {
        timestamp,
        nonce,
        signature: base64_encode(der.as_bytes()),
    })
}

#[cfg(windows)]
fn protect_key(bytes: &[u8]) -> Result<Vec<u8>, String> { crypt_key(bytes, true) }
#[cfg(windows)]
fn unprotect_key(bytes: &[u8]) -> Result<Vec<u8>, String> { crypt_key(bytes, false) }
#[cfg(windows)]
fn crypt_key(bytes: &[u8], protect: bool) -> Result<Vec<u8>, String> {
    use windows_sys::Win32::Security::Cryptography::{CryptProtectData, CryptUnprotectData, CRYPT_INTEGER_BLOB, CRYPTPROTECT_UI_FORBIDDEN};
    use windows_sys::Win32::Foundation::LocalFree;
    let input = CRYPT_INTEGER_BLOB { cbData: bytes.len() as u32, pbData: bytes.as_ptr() as *mut u8 };
    let mut output = CRYPT_INTEGER_BLOB { cbData: 0, pbData: std::ptr::null_mut() };
    let ok = unsafe {
        if protect { CryptProtectData(&input, std::ptr::null(), std::ptr::null(), std::ptr::null_mut(), std::ptr::null(), CRYPTPROTECT_UI_FORBIDDEN, &mut output) }
        else { CryptUnprotectData(&input, std::ptr::null_mut(), std::ptr::null(), std::ptr::null_mut(), std::ptr::null(), CRYPTPROTECT_UI_FORBIDDEN, &mut output) }
    };
    if ok == 0 { return Err(format!("Windows 设备密钥保护失败: {}", std::io::Error::last_os_error())); }
    let value = unsafe { std::slice::from_raw_parts(output.pbData, output.cbData as usize).to_vec() };
    unsafe { LocalFree(output.pbData as *mut std::ffi::c_void); }
    Ok(value)
}
// Only used by the isolated host-side protocol test harness, never shipped.
#[cfg(not(windows))]
fn protect_key(bytes: &[u8]) -> Result<Vec<u8>, String> { Ok(bytes.to_vec()) }
#[cfg(not(windows))]
fn unprotect_key(bytes: &[u8]) -> Result<Vec<u8>, String> { Ok(bytes.to_vec()) }
