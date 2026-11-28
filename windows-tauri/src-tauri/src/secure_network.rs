//! Authenticated LAN transport. Pins the exact DER certificate before any HTTP
//! data is sent, and only releases the local instance token to its fixed origin.
use base64::Engine;
use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::pki_types::{CertificateDer, ServerName, UnixTime};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{sync::Arc, time::Duration};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SeqraHttpRequest {
    pub url: String,
    pub method: String,
    #[serde(default)] pub body: String,
    pub device_id: Option<String>,
    pub certificate_sha256: Option<String>,
}
#[derive(Serialize)]
pub struct SeqraHttpResponse { pub status: u16, pub body: String }

#[derive(Debug)]
struct PinnedCertificate { digest: Vec<u8>, algorithms: rustls::crypto::WebPkiSupportedAlgorithms }
impl ServerCertVerifier for PinnedCertificate {
    fn verify_server_cert(&self, end_entity: &CertificateDer<'_>, _: &[CertificateDer<'_>], _: &ServerName<'_>, _: &[u8], _: UnixTime) -> Result<ServerCertVerified, rustls::Error> {
        let actual = Sha256::digest(end_entity.as_ref());
        if actual.as_slice() == self.digest { Ok(ServerCertVerified::assertion()) }
        else { Err(rustls::Error::General("Seqra certificate fingerprint mismatch; pair again using the trusted host".into())) }
    }
    fn verify_tls12_signature(&self, message: &[u8], cert: &CertificateDer<'_>, dss: &rustls::DigitallySignedStruct) -> Result<HandshakeSignatureValid, rustls::Error> {
        rustls::crypto::verify_tls12_signature(message, cert, dss, &self.algorithms)
    }
    fn verify_tls13_signature(&self, message: &[u8], cert: &CertificateDer<'_>, dss: &rustls::DigitallySignedStruct) -> Result<HandshakeSignatureValid, rustls::Error> {
        rustls::crypto::verify_tls13_signature(message, cert, dss, &self.algorithms)
    }
    fn supported_verify_schemes(&self) -> Vec<rustls::SignatureScheme> { self.algorithms.supported_schemes() }
}

pub fn validate_endpoint(url: &reqwest::Url) -> Result<bool, String> {
    if !url.username().is_empty() || url.password().is_some() || url.fragment().is_some() { return Err("服务器地址不能包含账号或片段".into()); }
    if url.path() != "/health" && !url.path().starts_with("/api/v1/") { return Err("不支持的 Seqra 接口".into()); }
    let local = matches!(url.host_str(), Some("127.0.0.1" | "localhost" | "[::1]" | "::1")) && url.scheme() == "http" && url.port_or_known_default() == Some(3100);
    if !local && url.scheme() != "https" { return Err("远程同步必须使用 HTTPS，请使用新的安全配对信息".into()); }
    Ok(local)
}

fn pin_client(pin: &str) -> Result<reqwest::ClientBuilder, String> {
    let digest = base64::engine::general_purpose::STANDARD.decode(pin.trim()).map_err(|_| "证书指纹格式无效")?;
    if digest.len() != 32 { return Err("证书指纹必须是 SHA-256".into()); }
    let provider = rustls::crypto::ring::default_provider();
    let verifier = Arc::new(PinnedCertificate { digest, algorithms: provider.signature_verification_algorithms });
    let tls = rustls::ClientConfig::builder_with_provider(Arc::new(provider))
        .with_safe_default_protocol_versions().map_err(|e| e.to_string())?
        .dangerous().with_custom_certificate_verifier(verifier).with_no_client_auth();
    Ok(reqwest::Client::builder().tls_backend_preconfigured(tls))
}

#[cfg_attr(windows, tauri::command)]
pub async fn seqra_http_request(request: SeqraHttpRequest) -> Result<SeqraHttpResponse, String> {
    let url = reqwest::Url::parse(&request.url).map_err(|_| "服务器地址无效")?;
    let local = validate_endpoint(&url)?;
    let builder = if local { reqwest::Client::builder() } else {
        pin_client(request.certificate_sha256.as_deref().ok_or("请先输入来自服务器的完整配对信息或证书指纹")?)?
    };
    let client = builder.redirect(reqwest::redirect::Policy::none()).no_proxy().timeout(Duration::from_secs(15)).build().map_err(|e| format!("创建安全连接失败: {e}"))?;
    let method = reqwest::Method::from_bytes(request.method.to_uppercase().as_bytes()).map_err(|_| "请求方法无效")?;
    if ![reqwest::Method::GET, reqwest::Method::POST, reqwest::Method::PATCH, reqwest::Method::DELETE].contains(&method) { return Err("不支持的请求方法".into()); }
    let mut outgoing = client.request(method.clone(), url.clone()).header("Content-Type", "application/json");
    if local {
        if url.path() != "/health" {
            let base = std::env::var("APPDATA").map_err(|_| "无法定位本机服务授权")?;
            let token = std::fs::read_to_string(std::path::Path::new(&base).join("Seqra/security/desktop-token")).map_err(|_| "本机同步服务尚未就绪，请先启动服务")?;
            outgoing = outgoing.header("x-seqra-desktop-token", token.trim());
        }
    } else if let Some(id) = request.device_id {
        crate::identity::get_or_create_identity()?;
        let path = match url.query() { Some(query) => format!("{}?{}", url.path(), query), None => url.path().into() };
        let signed = crate::identity::sign_request(method.as_str(), &path, &request.body)?;
        outgoing = outgoing.header("x-seqra-device-id", id).header("x-seqra-timestamp", signed.timestamp.to_string()).header("x-seqra-nonce", signed.nonce).header("x-seqra-signature", signed.signature);
    }
    let mut response = outgoing.body(request.body).send().await.map_err(|e| format!("安全连接失败（请核对地址与证书指纹）: {e}"))?;
    let status = response.status().as_u16();
    let mut bytes = Vec::new();
    while let Some(chunk) = response.chunk().await.map_err(|e| format!("读取同步响应失败: {e}"))? {
        if bytes.len() + chunk.len() > 32 * 1024 * 1024 { return Err("同步响应超过 32 MB，请检查服务器".into()); }
        bytes.extend_from_slice(&chunk);
    }
    let body = String::from_utf8(bytes).map_err(|_| "同步响应不是有效文本")?;
    Ok(SeqraHttpResponse { status, body })
}
